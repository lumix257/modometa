#include <Geode/Geode.hpp>
#include <Geode/modify/PlayLayer.hpp>

#include <algorithm>
#include <array>
#include <cmath>
#include <limits>
#include <utility>
#include <vector>

using namespace geode::prelude;

namespace lumixpilot {

static constexpr int kBubbleTag = 0x4C504231;
static constexpr int kRendererTag = 0x4C505232;
static constexpr int kPanelTag = 0x4C505033;
static constexpr float kGameUnitsPerSecond = 60.f;

struct BrainState {
    bool enabled = false;
    bool showPath = true;
    bool autoRetry = true;

    GJGameLevel* level = nullptr;
    float bestProgress = 0.f;
    int deaths = 0;

    bool jumpPressed = false;
    float pulseRemaining = 0.f;
    float jumpCooldown = 0.f;

    bool hasMotionSample = false;
    cocos2d::CCPoint lastPosition{};
    float speedX = 0.f;          // observed units per second
    float speedY = 0.f;          // observed units per second
    float accelerationY = 0.f;   // observed units per second squared

    int hazardsAhead = 0;
    float nextHazardGap = -1.f;

    bool deathHandled = false;
    bool pendingRetry = false;
    float retryTimer = 0.f;
};

static BrainState g_state;

static void bindLevel(GJGameLevel* level) {
    if (g_state.level == level) return;
    g_state = BrainState{};
    g_state.level = level;
}

static float clampf(float value, float low, float high) {
    return std::max(low, std::min(value, high));
}

static float distance(cocos2d::CCPoint a, cocos2d::CCPoint b) {
    const float dx = a.x - b.x;
    const float dy = a.y - b.y;
    return std::sqrt(dx * dx + dy * dy);
}

static cocos2d::CCRect rectInNode(
    cocos2d::CCNode* from,
    cocos2d::CCRect rect,
    cocos2d::CCNode* to
) {
    if (!from || !to) return rect;

    const std::array<cocos2d::CCPoint, 4> corners = {{
        {rect.origin.x, rect.origin.y},
        {rect.origin.x + rect.size.width, rect.origin.y},
        {rect.origin.x, rect.origin.y + rect.size.height},
        {rect.origin.x + rect.size.width, rect.origin.y + rect.size.height}
    }};

    float minX = std::numeric_limits<float>::max();
    float minY = std::numeric_limits<float>::max();
    float maxX = std::numeric_limits<float>::lowest();
    float maxY = std::numeric_limits<float>::lowest();

    for (auto const& corner : corners) {
        auto point = to->convertToNodeSpace(from->convertToWorldSpace(corner));
        minX = std::min(minX, point.x);
        minY = std::min(minY, point.y);
        maxX = std::max(maxX, point.x);
        maxY = std::max(maxY, point.y);
    }

    return cocos2d::CCRect(minX, minY, maxX - minX, maxY - minY);
}

struct HazardInfo {
    GameObject* object = nullptr;
    cocos2d::CCRect rect{};
    float gap = std::numeric_limits<float>::infinity();
};

static std::vector<HazardInfo> scanHazards(
    PlayLayer* layer,
    PlayerObject* player,
    float maxDistance
) {
    std::vector<HazardInfo> result;
    if (!layer || !player || !player->getParent()) return result;

    const auto playerRect = player->getObjectRect();
    const float playerRight = playerRect.origin.x + playerRect.size.width;
    for (auto* object : layer->m_hazardCollisionObjects) {
        if (!object || object->m_isDisabled || object->m_shouldDeactivate || !object->getParent()) {
            continue;
        }

        auto rect = rectInNode(object->getParent(), object->getObjectRect(), player->getParent());
        const float gap = rect.origin.x - playerRight;
        if (gap < -std::max(42.f, playerRect.size.width * 1.5f) || gap > maxDistance) continue;

        // Keep the complete horizontal hazard window. Vertical reachability is
        // evaluated by the same physics simulation that draws the route.
        result.push_back({object, rect, gap});
    }

    std::sort(result.begin(), result.end(), [](HazardInfo const& a, HazardInfo const& b) {
        return a.gap < b.gap;
    });
    return result;
}

static float horizontalSpeed(PlayerObject* player) {
    if (std::abs(g_state.speedX) > 40.f && std::abs(g_state.speedX) < 5000.f) {
        return g_state.speedX;
    }

    if (!player) return 0.f;
    // GD's getCurrentXVelocity() is expressed in game-frame units (60 Hz),
    // not in physics substeps. Convert to world units per second exactly once.
    const float direction = player->m_isGoingLeft ? -1.f : 1.f;
    return static_cast<float>(player->getCurrentXVelocity()) * kGameUnitsPerSecond * direction;
}

static void sampleMotion(PlayerObject* player, float dt) {
    if (!player) return;

    const auto position = player->getPosition();
    if (g_state.hasMotionSample && dt > 0.001f && dt < 0.12f) {
        const float measuredX = (position.x - g_state.lastPosition.x) / dt;
        const float measuredY = (position.y - g_state.lastPosition.y) / dt;

        if (std::abs(measuredX) < 5000.f) {
            g_state.speedX = g_state.speedX == 0.f
                ? measuredX
                : g_state.speedX * 0.42f + measuredX * 0.58f;
        }

        if (std::abs(measuredY) < 5000.f) {
            const float oldY = g_state.speedY;
            g_state.speedY = g_state.speedY * 0.36f + measuredY * 0.64f;
            const float measuredAcceleration = (g_state.speedY - oldY) / dt;
            if (std::abs(measuredAcceleration) < 5000.f) {
                g_state.accelerationY = g_state.accelerationY * 0.45f + measuredAcceleration * 0.55f;
            }
        }
    }

    g_state.lastPosition = position;
    g_state.hasMotionSample = true;

    if (player->m_isOnGround || player->m_touchingGround) {
        g_state.speedY = 0.f;
        g_state.accelerationY = 0.f;
    }
}

static void sendJumpInput(PlayLayer* layer, bool down) {
    if (!layer || !layer->m_player1 || g_state.jumpPressed == down) return;

    // Queue before PlayLayer::update. The game's processCommands /
    // processQueuedButtons path consumes this during the upcoming physics
    // tick, exactly like a normal touch input. isPlayer2=false targets P1.
    // Timestamp 0 makes the command eligible on the next queue-processing
    // pass instead of leaving it stranded behind a future timestamp.
    layer->queueButton(1, down, false, 0.0);
    g_state.jumpPressed = down;
    log::info("Lumix Pilot input queued: {} | grounded={} | mode={} | yVel={:.3f}",
        down ? "PRESS" : "RELEASE",
        (layer->m_player1->m_isOnGround || layer->m_player1->m_touchingGround),
        layer->m_player1->m_isBird ? "UFO" :
            layer->m_player1->m_isRobot ? "ROBOT" :
            layer->m_player1->m_isBall ? "BALL" :
            layer->m_player1->m_isSpider ? "SPIDER" :
            layer->m_player1->m_isShip ? "SHIP" :
            layer->m_player1->m_isDart ? "WAVE" :
            layer->m_player1->m_isSwing ? "SWING" : "CUBE",
        static_cast<float>(layer->m_player1->m_yVelocity));
}

static void stopInput(PlayLayer* layer) {
    if (g_state.jumpPressed) sendJumpInput(layer, false);
    g_state.pulseRemaining = 0.f;
    g_state.jumpCooldown = 0.f;
}

static void scoreDeath(PlayLayer* layer) {
    const float progress = layer ? layer->getCurrentPercent() : 0.f;
    g_state.bestProgress = std::max(g_state.bestProgress, progress);
    g_state.deaths += 1;
}

static int countHazardCluster(std::vector<HazardInfo> const& hazards) {
    if (hazards.empty()) return 0;

    int count = 1;
    float clusterRight = hazards.front().rect.origin.x + hazards.front().rect.size.width;

    for (size_t i = 1; i < hazards.size() && i < 8; ++i) {
        const float nextLeft = hazards[i].rect.origin.x;
        if (nextLeft - clusterRight > 48.f) break;
        clusterRight = std::max(
            clusterRight,
            hazards[i].rect.origin.x + hazards[i].rect.size.width
        );
        ++count;
    }
    return count;
}

static float jumpLeadDistance(
    PlayerObject* player,
    std::vector<HazardInfo> const& hazards
) {
    if (!player || hazards.empty()) return 0.f;

    const float speed = std::abs(horizontalSpeed(player));
    const int clusterSize = countHazardCluster(hazards);

    // A longer cluster needs an earlier take-off. The lead is based on
    // measured movement per second, not a fixed 112-unit threshold.
    const float leadTime = 0.28f + std::min(4, std::max(0, clusterSize - 1)) * 0.05f;
    const float widthBonus = std::min(160.f, hazards.front().rect.size.width) * 0.25f;
    return clampf(speed * leadTime + 72.f + widthBonus, 210.f, 680.f);
}


struct RouteChoice {
    bool jump = false;
    bool launched = false;
    float delay = -1.f;
    float safeTime = 0.f;
    bool survives = false;
    bool hit = false;
    cocos2d::CCPoint endpoint{};
    std::vector<cocos2d::CCPoint> points;
};

static bool supportsTapPrediction(PlayerObject* player) {
    if (!player) return false;

    // The current deterministic tap model covers Cube, Robot and UFO.
    // Ball and Spider need surface/teleport simulation; continuous modes
    // have their own controller and are deliberately not passed through here.
    if (player->m_isShip || player->m_isDart || player->m_isSwing ||
        player->m_isBall || player->m_isSpider) {
        return false;
    }

    if (!player->m_isBird && (!std::isfinite(player->m_yStart) || player->m_yStart <= 0.5)) {
        return false;
    }
    return true;
}

static float nativeVerticalSpeed(PlayerObject* player) {
    if (!player) return 0.f;
    // PlayerObject::m_yVelocity uses the same 60 Hz game-frame scale as
    // updateJump; convert it to world units per second.
    return static_cast<float>(player->m_yVelocity) * kGameUnitsPerSecond;
}

static float nativeGravityAcceleration(PlayerObject* player) {
    if (!player) return -3000.f;

    const float gravity = std::isfinite(player->m_gravity) && player->m_gravity > 0.01
        ? static_cast<float>(player->m_gravity)
        : 0.9582f;
    const float gravityMod = std::isfinite(player->m_gravityMod) && player->m_gravityMod > 0.01f
        ? player->m_gravityMod
        : 1.f;
    const float flip = player->m_isUpsideDown ? 1.f : -1.f;

    // updateJump applies a mode-specific multiplier to gravity. Cube uses 1.0,
    // Robot uses 0.9, and UFO uses the lower flying-mode factor.
    float modeFactor = 1.f;
    if (player->m_isRobot) modeFactor = 0.9f;
    else if (player->m_isBird) modeFactor = 0.45f;

    // m_gravity changes m_yVelocity in 60 Hz units. Convert the resulting
    // velocity-per-frame to acceleration-per-second squared.
    return flip * gravity * gravityMod * modeFactor *
        kGameUnitsPerSecond * kGameUnitsPerSecond;
}

static float tapJumpVerticalSpeed(PlayerObject* player) {
    if (!player) return 0.f;

    float impulse = 0.f;
    if (player->m_isBird) {
        // The 2.2091 UFO branch sets vertical velocity to 7 (normal)
        // or 8 (mini) game-frame units on a buffered tap.
        impulse = player->m_vehicleSize == 1.f ? 7.f : 8.f;
    } else {
        impulse = static_cast<float>(player->m_yStart);
        if (player->m_isRobot) impulse *= 0.5f;
    }

    const float vehicleScale = player->m_vehicleSize == 1.f ? 1.f : 0.8f;
    const float flip = player->m_isUpsideDown ? -1.f : 1.f;
    return impulse * vehicleScale * flip * kGameUnitsPerSecond;
}

static RouteChoice simulateTapRoute(
    PlayerObject* player,
    std::vector<HazardInfo> const& hazards,
    bool requestJump,
    float launchDelay,
    float horizon
) {
    RouteChoice route{};
    if (!player || !player->getParent() || !supportsTapPrediction(player)) {
        return route;
    }

    const bool grounded = player->m_isOnGround || player->m_touchingGround;
    const bool canLaunch = grounded || player->m_isBird;
    const bool willLaunch = requestJump && canLaunch;
    const auto origin = player->getPosition();
    const float vx = horizontalSpeed(player);
    float vy = nativeVerticalSpeed(player);
    const float gravity = nativeGravityAcceleration(player);
    const auto playerRect = player->getObjectRect();
    const float halfW = std::max(8.f, playerRect.size.width * 0.42f);
    const float halfH = std::max(8.f, playerRect.size.height * 0.42f);

    float x = origin.x;
    float y = origin.y;
    constexpr float dt = 1.f / 240.f;
    const int maxSteps = std::max(1, static_cast<int>(std::ceil(horizon / dt)));
    route.points.reserve(static_cast<size_t>(maxSteps) + 1);
    route.points.push_back(origin);

    for (int step = 1; step <= maxSteps; ++step) {
        const float t = static_cast<float>(step) * dt;

        if (!route.launched && willLaunch && t >= std::max(0.f, launchDelay)) {
            vy = tapJumpVerticalSpeed(player);
            route.launched = true;
            route.jump = true;
            route.delay = launchDelay;
        }

        // Semi-implicit integration in the engine's 240 Hz substep cadence.
        vy += gravity * dt;
        x += vx * dt;
        y += vy * dt;

        const cocos2d::CCRect playerBox(
            x - halfW, y - halfH, halfW * 2.f, halfH * 2.f
        );

        for (auto const& hazard : hazards) {
            if (hazard.rect.intersectsRect(playerBox)) {
                route.hit = true;
                route.safeTime = t - dt;
                route.endpoint = cocos2d::CCPoint(x, y);
                route.points.push_back(route.endpoint);
                return route;
            }
        }

        route.safeTime = t;
        route.endpoint = cocos2d::CCPoint(x, y);
        route.points.push_back(route.endpoint);
    }

    route.survives = !route.hit;
    route.delay = route.launched ? launchDelay : -1.f;
    return route;
}

static RouteChoice evaluateTapRoutes(
    PlayerObject* player,
    std::vector<HazardInfo> const& hazards
) {
    RouteChoice best{};
    if (!player || hazards.empty() || !supportsTapPrediction(player)) return best;

    float bestScore = -std::numeric_limits<float>::infinity();
    for (int candidate = -1; candidate <= 12; ++candidate) {
        const bool requestJump = candidate >= 0;
        const float delay = requestJump ? candidate * 0.045f : -1.f;
        auto route = simulateTapRoute(player, hazards, requestJump, delay, 1.35f);
        const float score = route.safeTime + (route.survives ? 10.f : 0.f);

        if (score > bestScore) {
            bestScore = score;
            best = std::move(route);
        }
    }
    return best;
}

static void pilotTick(PlayLayer* layer, float dt) {
    if (!layer || !layer->m_player1) return;

    auto* player = layer->m_player1;
    sampleMotion(player, dt);

    if (g_state.enabled && player->m_isDead && !g_state.deathHandled) {
        g_state.deathHandled = true;
        stopInput(layer);
        scoreDeath(layer);

        if (g_state.autoRetry) {
            g_state.pendingRetry = true;
            g_state.retryTimer = 0.f;
        }
        return;
    }

    if (g_state.pendingRetry) {
        g_state.retryTimer += dt;
        if (g_state.retryTimer >= 0.75f) {
            g_state.pendingRetry = false;
            g_state.deathHandled = false;
            // Practice Mode returns to the current checkpoint; normal mode restarts.
            layer->resumeAndRestart(!layer->m_isPracticeMode);
        }
        return;
    }

    if (!player->m_isDead) g_state.deathHandled = false;

    if (!g_state.enabled || !layer->isGameplayActive() || player->m_isDead) {
        stopInput(layer);
        return;
    }

    g_state.jumpCooldown = std::max(0.f, g_state.jumpCooldown - dt);

    const float speed = std::abs(horizontalSpeed(player));
    const float scanDistance = clampf(speed * 1.35f + 260.f, 900.f, 2600.f);
    auto hazards = scanHazards(layer, player, scanDistance);

    g_state.hazardsAhead = static_cast<int>(hazards.size());
    g_state.nextHazardGap = hazards.empty() ? -1.f : hazards.front().gap;

    const bool holdMode = player->m_isShip || player->m_isDart || player->m_isSwing;

    if (holdMode) {
        // In ship, wave and swing modes, holding moves the player upward.
        // This is intentionally a simple lane-avoidance controller; it is
        // not a replacement for a full 2.2 trigger/physics simulator.
        bool shouldHold = false;
        if (!hazards.empty()) {
            const auto& hazard = hazards.front();
            const float hazardCenterY = hazard.rect.origin.y + hazard.rect.size.height * 0.5f;
            const float playerY = player->getPositionY();

            if (hazardCenterY < playerY - 20.f) shouldHold = true;
            else if (hazardCenterY > playerY + 20.f) shouldHold = false;
            else shouldHold = playerY < hazard.rect.origin.y + hazard.rect.size.height + 42.f;
        }

        if (shouldHold != g_state.jumpPressed) sendJumpInput(layer, shouldHold);
        g_state.pulseRemaining = 0.f;
        return;
    }

    // Finish short click pulses. Hold modes are handled separately above.
    if (g_state.pulseRemaining > 0.f) {
        g_state.pulseRemaining -= dt;
        if (g_state.pulseRemaining <= 0.f) {
            g_state.pulseRemaining = 0.f;
            sendJumpInput(layer, false);
        }
    }

    if (hazards.empty() || g_state.jumpCooldown > 0.f || g_state.pulseRemaining > 0.f) {
        return;
    }

    const bool grounded = player->m_isOnGround || player->m_touchingGround;

    // Deterministic tap prediction is currently mode-correct for Cube,
    // Robot and UFO. Ball and Spider require surface-transition simulation;
    // never send them a Cube-style impulse.
    if (!supportsTapPrediction(player)) {
        stopInput(layer);
        return;
    }

    const bool canClickNow = grounded || player->m_isBird;
    if (!canClickNow) return;

    const float gap = hazards.front().gap;
    const auto route = evaluateTapRoutes(player, hazards);

    // Only trigger when the simulated jump survives farther than the
    // no-input route. Re-evaluate every frame, so the chosen take-off time
    // moves with the actual measured speed and level geometry.
    if (route.jump && route.delay <= 0.035f && gap > -72.f) {
        sendJumpInput(layer, true);
        g_state.pulseRemaining = player->m_isRobot ? 0.105f : 0.055f;
        g_state.jumpCooldown = player->m_isRobot ? 0.18f : 0.12f;
    }
}

class PredictionRenderer : public cocos2d::CCNode {
    PlayLayer* m_layer = nullptr;
    cocos2d::CCDrawNode* m_draw = nullptr;

public:
    static PredictionRenderer* create(PlayLayer* layer) {
        auto* ret = new PredictionRenderer();
        if (ret && ret->init(layer)) {
            ret->autorelease();
            return ret;
        }
        CC_SAFE_DELETE(ret);
        return nullptr;
    }

    bool init(PlayLayer* layer) {
        if (!CCNode::init()) return false;
        m_layer = layer;
        m_draw = cocos2d::CCDrawNode::create();
        if (!m_draw) return false;
        this->addChild(m_draw);
        this->scheduleUpdate();
        return true;
    }

    void update(float) override {
        if (!m_draw) return;
        m_draw->clear();

        if (!m_layer || !g_state.showPath || !m_layer->m_player1 ||
            m_layer->m_player1->m_isDead) return;

        auto* player = m_layer->m_player1;
        auto* parent = player->getParent();
        if (!parent) return;

        const auto hazards = scanHazards(
            m_layer, player,
            clampf(std::abs(horizontalSpeed(player)) * 1.35f + 260.f, 900.f, 2600.f)
        );

        auto toRenderer = [&](cocos2d::CCPoint point) {
            return this->convertToNodeSpace(parent->convertToWorldSpace(point));
        };

        if (!hazards.empty() && supportsTapPrediction(player)) {
            const auto baseline = simulateTapRoute(player, hazards, false, -1.f, 1.35f);
            const auto selected = evaluateTapRoutes(player, hazards);

            auto drawRoute = [&](RouteChoice const& route, float width,
                                 cocos2d::ccColor4F safeColor,
                                 cocos2d::ccColor4F dangerColor,
                                 bool endpoint) {
                if (route.points.size() < 2) return;
                auto previous = toRenderer(route.points.front());
                for (size_t i = 1; i < route.points.size(); ++i) {
                    const auto current = toRenderer(route.points[i]);
                    const auto color = route.hit && i + 1 == route.points.size()
                        ? dangerColor : safeColor;
                    m_draw->drawSegment(previous, current, width, color);
                    if (i % 8 == 0) m_draw->drawDot(current, 2.0f, color);
                    previous = current;
                }
                if (endpoint) {
                    const auto end = toRenderer(route.endpoint);
                    m_draw->drawDot(end, 5.5f, route.hit ? dangerColor : safeColor);
                }
            };

            // Dashed amber path = keep the current input unchanged.
            // Cyan path = the exact route chosen by the controller.
            drawRoute(
                baseline, 1.7f,
                cocos2d::ccColor4F{1.f, 0.72f, 0.18f, 0.60f},
                cocos2d::ccColor4F{1.f, 0.25f, 0.15f, 0.95f},
                false
            );
            if (selected.jump || selected.points.size() > 1) {
                drawRoute(
                    selected, 3.0f,
                    cocos2d::ccColor4F{0.10f, 0.86f, 1.f, 0.98f},
                    cocos2d::ccColor4F{1.f, 0.18f, 0.14f, 1.f},
                    true
                );
            }
        }

        // Mark several upcoming hazards, not just the closest one.
        const size_t markerCount = std::min<size_t>(hazards.size(), 7);
        for (size_t i = 0; i < markerCount; ++i) {
            auto const& hazard = hazards[i];
            const float x = hazard.rect.origin.x;
            const float low = hazard.rect.origin.y - 10.f;
            const float high = hazard.rect.origin.y + hazard.rect.size.height + 10.f;
            const auto a = toRenderer({x, low});
            const auto b = toRenderer({x, high});
            m_draw->drawSegment(a, b, i == 0 ? 2.2f : 1.2f,
                i == 0
                    ? cocos2d::ccColor4F{1.f, 0.30f, 0.18f, 0.95f}
                    : cocos2d::ccColor4F{1.f, 0.68f, 0.18f, 0.62f});
        }
    }
};

class PilotPanel : public cocos2d::CCLayerColor {
    ButtonSprite* m_autoButton = nullptr;
    ButtonSprite* m_pathButton = nullptr;
    ButtonSprite* m_retryButton = nullptr;
    cocos2d::CCLabelBMFont* m_stats = nullptr;
    PlayLayer* m_layer = nullptr;

    CCMenuItemSpriteExtra* addButton(
        cocos2d::CCMenu* menu,
        const char* text,
        cocos2d::CCPoint position,
        cocos2d::SEL_MenuHandler callback
    ) {
        auto* sprite = ButtonSprite::create(text, "bigFont.fnt", "GJ_button_01.png", 0.55f);
        auto* item = CCMenuItemSpriteExtra::create(sprite, this, callback);
        item->setPosition(position);
        menu->addChild(item);
        return item;
    }

    void refresh() {
        if (m_autoButton) m_autoButton->setString(g_state.enabled ? "AUTO: ON" : "AUTO: OFF");
        if (m_pathButton) m_pathButton->setString(g_state.showPath ? "PATH: ON" : "PATH: OFF");
        if (m_retryButton) m_retryButton->setString(g_state.autoRetry ? "RETRY: ON" : "RETRY: OFF");

        if (m_stats) {
            const std::string line = fmt::format(
                "BEST {:.1f}%   DEATHS {}   AHEAD {}   GAP {}",
                g_state.bestProgress,
                g_state.deaths,
                g_state.hazardsAhead,
                g_state.nextHazardGap < 0.f
                    ? std::string("--")
                    : fmt::format("{:.0f}", g_state.nextHazardGap)
            );
            m_stats->setString(line.c_str());
        }
    }

public:
    static PilotPanel* create(PlayLayer* layer) {
        auto* ret = new PilotPanel();
        if (ret && ret->initWithColor({0, 0, 0, 175})) {
            ret->autorelease();
            ret->m_layer = layer;
            ret->scheduleUpdate();
            ret->build();
            return ret;
        }
        CC_SAFE_DELETE(ret);
        return nullptr;
    }

    void build() {
        const auto size = cocos2d::CCDirector::sharedDirector()->getWinSize();
        const auto center = cocos2d::CCPoint(size.width * 0.5f, size.height * 0.5f);

        auto* panel = cocos2d::CCLayerColor::create(
            cocos2d::ccColor4B{8, 12, 20, 248}, 360.f, 260.f
        );
        panel->setPosition({center.x - 180.f, center.y - 130.f});
        this->addChild(panel);

        auto* title = cocos2d::CCLabelBMFont::create("LUMIX PILOT", "bigFont.fnt");
        title->setPosition({center.x, center.y + 91.f});
        title->setScale(0.9f);
        this->addChild(title);

        m_stats = cocos2d::CCLabelBMFont::create("", "chatFont.fnt");
        m_stats->setPosition({center.x, center.y + 59.f});
        m_stats->setScale(0.58f);
        this->addChild(m_stats);

        auto* menu = cocos2d::CCMenu::create();
        menu->setPosition({0.f, 0.f});
        this->addChild(menu, 2);

        auto* autoItem = addButton(menu, "AUTO: OFF", {center.x, center.y + 20.f}, menu_selector(PilotPanel::onAuto));
        m_autoButton = static_cast<ButtonSprite*>(autoItem->getNormalImage());

        auto* pathItem = addButton(menu, "PATH: ON", {center.x, center.y - 22.f}, menu_selector(PilotPanel::onPath));
        m_pathButton = static_cast<ButtonSprite*>(pathItem->getNormalImage());

        auto* retryItem = addButton(menu, "RETRY: ON", {center.x, center.y - 64.f}, menu_selector(PilotPanel::onRetry));
        m_retryButton = static_cast<ButtonSprite*>(retryItem->getNormalImage());

        addButton(menu, "CLOSE", {center.x, center.y - 106.f}, menu_selector(PilotPanel::onClose));
        refresh();
    }

    void update(float) override {
        // Keep AHEAD/GAP telemetry live while AUTO is running.
        refresh();
    }

    void onAuto(cocos2d::CCObject*) {
        g_state.enabled = !g_state.enabled;
        refresh();
    }

    void onPath(cocos2d::CCObject*) {
        g_state.showPath = !g_state.showPath;
        refresh();
    }

    void onRetry(cocos2d::CCObject*) {
        g_state.autoRetry = !g_state.autoRetry;
        refresh();
    }

    void onClose(cocos2d::CCObject*) {
        if (m_layer) m_layer->removeChildByTag(kPanelTag, true);
    }
};

class PilotBubble : public cocos2d::CCLayer {
    PlayLayer* m_layer = nullptr;
    bool m_pressed = false;
    bool m_dragged = false;
    cocos2d::CCPoint m_startTouch{};
    cocos2d::CCPoint m_dragOffset{};
    cocos2d::CCDrawNode* m_disc = nullptr;

public:
    static PilotBubble* create(PlayLayer* layer) {
        auto* ret = new PilotBubble();
        if (ret && ret->init(layer)) {
            ret->autorelease();
            return ret;
        }
        CC_SAFE_DELETE(ret);
        return nullptr;
    }

    bool init(PlayLayer* layer) {
        if (!CCLayer::init()) return false;
        m_layer = layer;
        this->setContentSize({58.f, 58.f});
        this->setAnchorPoint({0.5f, 0.5f});
        this->setTouchMode(kCCTouchesOneByOne);
        this->setTouchPriority(-500);
        this->setTouchEnabled(true);

        m_disc = cocos2d::CCDrawNode::create();
        if (!m_disc) return false;
        m_disc->drawDot({29.f, 29.f}, 26.f, cocos2d::ccColor4F{0.035f, 0.11f, 0.20f, 0.94f});
        m_disc->drawCircle(
            {29.f, 29.f}, 26.f,
            cocos2d::ccColor4F{0.32f, 0.78f, 1.f, 0.98f},
            2.f,
            cocos2d::ccColor4F{0.f, 0.f, 0.f, 0.f},
            48
        );
        this->addChild(m_disc);

        auto* label = cocos2d::CCLabelBMFont::create("AI", "bigFont.fnt");
        label->setPosition({29.f, 29.f});
        label->setScale(0.66f);
        this->addChild(label);

        const auto size = cocos2d::CCDirector::sharedDirector()->getWinSize();
        this->setPosition({38.f, size.height * 0.55f});
        return true;
    }

    bool ccTouchBegan(cocos2d::CCTouch* touch, cocos2d::CCEvent*) override {
        if (!touch || !this->getParent()) return false;

        const auto local = this->convertToNodeSpace(touch->getLocation());
        if (distance(local, {29.f, 29.f}) > 29.f) return false;

        const auto parentPoint = this->getParent()->convertToNodeSpace(touch->getLocation());
        m_startTouch = parentPoint;
        m_dragOffset = cocos2d::CCPoint(
            this->getPositionX() - parentPoint.x,
            this->getPositionY() - parentPoint.y
        );
        m_pressed = true;
        m_dragged = false;
        return true;
    }

    void ccTouchMoved(cocos2d::CCTouch* touch, cocos2d::CCEvent*) override {
        if (!m_pressed || !touch || !this->getParent()) return;

        const auto point = this->getParent()->convertToNodeSpace(touch->getLocation());
        if (!m_dragged && distance(point, m_startTouch) > 7.f) m_dragged = true;

        if (m_dragged) {
            const auto size = cocos2d::CCDirector::sharedDirector()->getWinSize();
            const float x = clampf(point.x + m_dragOffset.x, 31.f, size.width - 31.f);
            const float y = clampf(point.y + m_dragOffset.y, 31.f, size.height - 31.f);
            this->setPosition({x, y});
        }
    }

    void ccTouchEnded(cocos2d::CCTouch*, cocos2d::CCEvent*) override {
        if (!m_pressed) return;
        m_pressed = false;

        if (!m_dragged && m_layer && !m_layer->getChildByTag(kPanelTag)) {
            auto* panel = PilotPanel::create(m_layer);
            if (panel) {
                panel->setTag(kPanelTag);
                m_layer->addChild(panel, 11000);
            }
        }
    }

    void ccTouchCancelled(cocos2d::CCTouch*, cocos2d::CCEvent*) override {
        m_pressed = false;
        m_dragged = false;
    }
};

class $modify(LumixPilotPlayLayer, PlayLayer) {
    bool init(GJGameLevel* level, bool dontCreateObjects) {
        if (!PlayLayer::init(level, dontCreateObjects)) return false;
        bindLevel(level);
        return true;
    }

    void onEnterTransitionDidFinish() {
        PlayLayer::onEnterTransitionDidFinish();
        bindLevel(m_level);

        if (!this->getChildByTag(kBubbleTag)) {
            if (auto* bubble = PilotBubble::create(this)) {
                bubble->setTag(kBubbleTag);
                this->addChild(bubble, 10000);
            }
        }

        if (!this->getChildByTag(kRendererTag)) {
            if (auto* renderer = PredictionRenderer::create(this)) {
                renderer->setTag(kRendererTag);
                this->addChild(renderer, 9000);
            }
        }
    }

    void update(float dt) {
        pilotTick(this, dt);
        PlayLayer::update(dt);
    }

    void onQuit() {
        stopInput(this);
        PlayLayer::onQuit();
    }
};

} // namespace lumixpilot
