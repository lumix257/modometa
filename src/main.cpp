#include <Geode/Geode.hpp>
#include <Geode/modify/PlayLayer.hpp>
#include <array>
#include <cmath>
#include <limits>

using namespace geode::prelude;

namespace lumixpilot {

struct BrainState {
    bool enabled = false;
    bool showPath = true;
    bool autoRetry = true;

    GJGameLevel* level = nullptr;
    int candidate = 0;
    int totalAttempts = 0;
    float bestProgress = 0.f;
    std::array<float, 5> scoreSum{};
    std::array<int, 5> scoreCount{};
    float lastProgress = 0.f;

    float jumpCooldown = 0.f;
    float pulseRemaining = 0.f;
    bool jumpPressed = false;

    bool deathHandled = false;
    bool pendingRetry = false;
    float retryTimer = 0.f;
};

static BrainState g_state;
static constexpr std::array<float, 5> kTimingOffsets = {-36.f, -18.f, 0.f, 18.f, 36.f};

static int chooseCandidate() {
    for (int i = 0; i < static_cast<int>(kTimingOffsets.size()); ++i) {
        if (g_state.scoreCount[i] == 0) return i;
    }

    int best = 0;
    double bestValue = -std::numeric_limits<double>::infinity();
    const double logTotal = std::log(static_cast<double>(g_state.totalAttempts) + 1.0);

    for (int i = 0; i < static_cast<int>(kTimingOffsets.size()); ++i) {
        const double mean = g_state.scoreSum[i] / std::max(1, g_state.scoreCount[i]);
        const double explore = 18.0 * std::sqrt(logTotal / g_state.scoreCount[i]);
        const double value = mean + explore;
        if (value > bestValue) {
            bestValue = value;
            best = i;
        }
    }
    return best;
}

static void bindLevel(GJGameLevel* level) {
    if (g_state.level == level) return;
    g_state = BrainState{};
    g_state.level = level;
    g_state.candidate = chooseCandidate();
}

struct HazardInfo {
    GameObject* object = nullptr;
    cocos2d::CCRect rect{};
    float gap = std::numeric_limits<float>::infinity();
};

static HazardInfo findNearestHazard(PlayLayer* layer, PlayerObject* player, float maxDistance = 900.f) {
    HazardInfo nearest;
    if (!layer || !player) return nearest;

    const auto playerRect = player->getObjectRect();
    const float playerRight = playerRect.origin.x + playerRect.size.width;

    for (auto* object : layer->m_hazardCollisionObjects) {
        if (!object || object->m_isDisabled || object->m_shouldDeactivate) continue;

        const auto rect = object->getObjectRect();
        const float gap = rect.origin.x - playerRight;
        if (gap < -24.f || gap > maxDistance) continue;

        if (gap < nearest.gap) {
            nearest.object = object;
            nearest.rect = rect;
            nearest.gap = gap;
        }
    }
    return nearest;
}

static void setJump(PlayerObject* player, bool down) {
    if (!player) return;
    if (down && !g_state.jumpPressed) {
        player->pushButton(PlayerButton::Jump);
        g_state.jumpPressed = true;
    } else if (!down && g_state.jumpPressed) {
        player->releaseButton(PlayerButton::Jump);
        g_state.jumpPressed = false;
    }
}

static void stopJump(PlayerObject* player) {
    if (player) player->releaseButton(PlayerButton::Jump);
    g_state.jumpPressed = false;
    g_state.pulseRemaining = 0.f;
}

static void scoreAttempt(PlayLayer* layer) {
    const float progress = layer ? layer->getCurrentPercent() : 0.f;
    g_state.lastProgress = progress;
    g_state.bestProgress = std::max(g_state.bestProgress, progress);

    const int candidate = std::clamp(g_state.candidate, 0, 4);
    g_state.scoreSum[candidate] += progress;
    g_state.scoreCount[candidate] += 1;
    g_state.totalAttempts += 1;
    g_state.candidate = chooseCandidate();

    g_state.jumpCooldown = 0.f;
    g_state.pulseRemaining = 0.f;
    g_state.jumpPressed = false;
}

static void pilotTick(PlayLayer* layer, float dt) {
    if (!layer || !layer->m_player1) return;

    auto* player = layer->m_player1;

    if (g_state.enabled && player->m_isDead && !g_state.deathHandled) {
        g_state.deathHandled = true;
        scoreAttempt(layer);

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
            // Practice mode returns to its most recent checkpoint. Normal mode restarts the level.
            layer->resumeAndRestart(!layer->m_isPracticeMode);
        }
        return;
    }

    if (!player->m_isDead) {
        g_state.deathHandled = false;
    }

    if (!g_state.enabled || !layer->isGameplayActive() || player->m_isDead) {
        return;
    }

    g_state.jumpCooldown = std::max(0.f, g_state.jumpCooldown - dt);
    if (g_state.pulseRemaining > 0.f) {
        g_state.pulseRemaining -= dt;
        if (g_state.pulseRemaining <= 0.f) {
            setJump(player, false);
        }
    }

    auto hazard = findNearestHazard(layer, player);
    const float offset = kTimingOffsets[std::clamp(g_state.candidate, 0, 4)];
    const float triggerDistance = std::clamp(112.f + offset, 48.f, 190.f);

    // Flight modes use a deliberately conservative vertical controller.
    // The selected hazard determines whether the next correction is upward or downward.
    if (player->isFlying() || player->m_isSwing) {
        bool shouldHold = false;
        if (hazard.object) {
            const float hazardY = hazard.rect.origin.y + hazard.rect.size.height * 0.5f;
            shouldHold = hazardY < player->getPositionY();
        } else {
            shouldHold = player->getPositionY() < 245.f;
        }

        setJump(player, shouldHold);
        return;
    }

    // Cube, robot, UFO, ball and spider use discrete taps. The live game's
    // own collision system decides whether each candidate was actually safe.
    const bool canTapNow =
        player->m_isOnGround ||
        player->m_touchingGround ||
        player->m_isBird ||
        player->m_isBall ||
        player->m_isSpider;

    if (hazard.object && hazard.gap <= triggerDistance &&
        hazard.gap >= -8.f && canTapNow && g_state.jumpCooldown <= 0.f &&
        g_state.pulseRemaining <= 0.f) {
        setJump(player, true);
        g_state.pulseRemaining = 0.045f;
        g_state.jumpCooldown = 0.30f;
    }
}

class PredictionRenderer : public cocos2d::CCNode {
protected:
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
        const auto origin = player->getPosition();
        const float vx = static_cast<float>(player->getCurrentXVelocity()) * 240.f;
        const float vy = static_cast<float>(player->getYVelocity()) * 60.f;
        const bool inverted = player->m_isUpsideDown;
        const bool flight = player->isFlying() || player->m_isSwing;

        cocos2d::CCPoint previous = this->convertToNodeSpace(
            player->getParent()->convertToWorldSpace(origin)
        );

        constexpr int steps = 18;
        constexpr float horizon = 0.55f;
        for (int i = 1; i <= steps; ++i) {
            const float t = horizon * static_cast<float>(i) / steps;
            const float x = origin.x + vx * t;
            float y = origin.y + vy * t;
            if (!flight) {
                const float gravity = inverted ? 260.f : -260.f;
                y += 0.5f * gravity * t * t;
            }

            const cocos2d::CCPoint world = player->getParent()->convertToWorldSpace({x, y});
            const cocos2d::CCPoint current = this->convertToNodeSpace(world);
            const cocos2d::CCRect forecastBox(x - 13.f, y - 13.f, 26.f, 26.f);

            bool danger = false;
            for (auto* object : m_layer->m_hazardCollisionObjects) {
                if (!object || object->m_isDisabled || object->m_shouldDeactivate) continue;
                if (forecastBox.intersectsRect(object->getObjectRect())) {
                    danger = true;
                    break;
                }
            }

            const cocos2d::ccColor4F color = danger
                ? cocos2d::ccColor4F{1.f, 0.22f, 0.18f, 0.95f}
                : cocos2d::ccColor4F{0.22f, 0.95f, 0.58f, 0.9f};
            m_draw->drawSegment(previous, current, 2.6f, color);
            previous = current;
        }

        auto nearest = findNearestHazard(m_layer, player, 700.f);
        if (nearest.object) {
            const float x = nearest.rect.origin.x;
            const float low = nearest.rect.origin.y - 28.f;
            const float high = nearest.rect.origin.y + nearest.rect.size.height + 28.f;
            const auto a = this->convertToNodeSpace(
                nearest.object->getParent()->convertToWorldSpace({x, low})
            );
            const auto b = this->convertToNodeSpace(
                nearest.object->getParent()->convertToWorldSpace({x, high})
            );
            m_draw->drawSegment(a, b, 2.f, cocos2d::ccColor4F{1.f, 0.25f, 0.18f, 0.85f});
        }
    }
};

class PilotPanel : public cocos2d::CCLayerColor {
    ButtonSprite* m_autoButton = nullptr;
    ButtonSprite* m_pathButton = nullptr;
    ButtonSprite* m_retryButton = nullptr;
    cocos2d::CCLabelBMFont* m_stats = nullptr;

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
            const auto offset = kTimingOffsets[std::clamp(g_state.candidate, 0, 4)];
            m_stats->setString(fmt::format(
                "BEST {:.1f}%   TRY {}   TIMING {:+.0f}",
                g_state.bestProgress, g_state.totalAttempts + 1, offset
            ).c_str());
        }
    }

public:
    static PilotPanel* create() {
        auto* ret = new PilotPanel();
        if (ret && ret->initWithColor({0, 0, 0, 175})) {
            ret->autorelease();
            ret->build();
            return ret;
        }
        CC_SAFE_DELETE(ret);
        return nullptr;
    }

    void build() {
        const auto size = cocos2d::CCDirector::sharedDirector()->getWinSize();
        const auto center = cocos2d::CCPoint(size.width * 0.5f, size.height * 0.5f);

        auto* panel = cocos2d::CCDrawNode::create();
        panel->drawRect(
            {center.x - 175.f, center.y - 135.f},
            {center.x + 175.f, center.y + 135.f},
            cocos2d::ccColor4F{0.035f, 0.055f, 0.09f, 0.98f},
            2.f,
            cocos2d::ccColor4F{0.22f, 0.62f, 1.f, 1.f}
        );
        this->addChild(panel);

        auto* title = cocos2d::CCLabelBMFont::create("LUMIX PILOT", "bigFont.fnt");
        title->setPosition({center.x, center.y + 96.f});
        title->setScale(0.9f);
        this->addChild(title);

        m_stats = cocos2d::CCLabelBMFont::create("", "chatFont.fnt");
        m_stats->setPosition({center.x, center.y + 65.f});
        m_stats->setScale(0.72f);
        this->addChild(m_stats);

        auto* menu = cocos2d::CCMenu::create();
        menu->setPosition({0.f, 0.f});
        this->addChild(menu, 2);

        m_autoButton = static_cast<ButtonSprite*>(
            addButton(menu, "AUTO: OFF", {center.x, center.y + 25.f}, menu_selector(PilotPanel::onAuto)).operator->()->getNormalImage()
        );
        auto* autoItem = static_cast<CCMenuItemSpriteExtra*>(menu->getChildren()->objectAtIndex(0));
        (void)autoItem;

        auto* pathItem = addButton(menu, "PATH: ON", {center.x, center.y - 18.f}, menu_selector(PilotPanel::onPath));
        m_pathButton = static_cast<ButtonSprite*>(pathItem->getNormalImage());

        auto* retryItem = addButton(menu, "RETRY: ON", {center.x, center.y - 61.f}, menu_selector(PilotPanel::onRetry));
        m_retryButton = static_cast<ButtonSprite*>(retryItem->getNormalImage());

        addButton(menu, "CLOSE", {center.x, center.y - 104.f}, menu_selector(PilotPanel::onClose));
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
        this->removeFromParentAndCleanup(true);
    }

    void update(float dt) override {
        CCLayerColor::update(dt);
        static float elapsed = 0.f;
        elapsed += dt;
        if (elapsed > 0.25f) {
            elapsed = 0.f;
            refresh();
        }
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

        auto* menu = cocos2d::CCMenu::create();
        menu->setPosition({0.f, 0.f});

        auto* circle = cocos2d::CCDrawNode::create();
        circle->drawDot({24.f, 24.f}, 23.f, cocos2d::ccColor4F{0.08f, 0.45f, 0.9f, 0.96f});
        auto* label = cocos2d::CCLabelBMFont::create("AI", "bigFont.fnt");
        label->setPosition({24.f, 24.f});
        label->setScale(0.68f);
        circle->addChild(label);

        auto* item = CCMenuItemSpriteExtra::create(circle, this, menu_selector(LumixPilotPlayLayer::onPilotMenu));
        item->setPosition({
            cocos2d::CCDirector::sharedDirector()->getWinSize().width - 38.f,
            cocos2d::CCDirector::sharedDirector()->getWinSize().height - 58.f
        });
        menu->addChild(item);
        this->addChild(menu, 10000);

        if (auto* renderer = PredictionRenderer::create(this)) {
            renderer->setTag(0x4C5052);
            this->addChild(renderer, 9000);
        }
    }

    void onPilotMenu(cocos2d::CCObject*) {
        if (this->getChildByTag(0x4C504E)) return;
        auto* panel = PilotPanel::create();
        if (panel) {
            panel->setTag(0x4C504E);
            this->addChild(panel, 11000);
            panel->scheduleUpdate();
        }
    }

    void update(float dt) {
        PlayLayer::update(dt);
        pilotTick(this, dt);
    }
};

} // namespace lumixpilot

