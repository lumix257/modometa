# Lumix Pilot

Experimental Android Geode mod for Geometry Dash 2.2091.

## v0.2.0 changes

- Replaced the top-right menu item with a circular touch control on the left side of the playfield.
- The AI bubble can be dragged around the screen. Touches outside its circular hit area are passed through to the game.
- Jump press/release now goes through Geometry Dash's own `handleButton` input path (Jump = button 1), rather than calling the player object directly.
- Cube/robot/ball/spider/UFO click eligibility is separated from ship/wave/swing hold control.
- Jump timing uses measured horizontal movement and a longer speed-scaled lead distance. Nearby hazards are clustered so multi-spike groups are noticed earlier.
- The path is estimated from observed player movement. When grounded, it stays level instead of incorrectly applying gravity to a grounded cube.
- Up to seven upcoming hazards are marked, rather than drawing only the nearest one.
- Retry and practice-checkpoint behavior remain available.

## Install

Build through GitHub Actions and install the combined `Lumix-Pilot-Android` artifact.

## Honest limitations

This is still a heuristic pilot, not a complete solver or a verified full-level bot. It reads the game's hazard collision list and predicts from observed motion; it does not yet run a cloned copy of the entire 2.2 physics/trigger system. Custom triggers, portals, moving hazards, dual sections, dash/teleport sequences and complex platformer gameplay can still defeat it. Ship/wave/swing steering is a basic vertical lane controller and needs real device testing.

Compilation proves only that the package builds. It does not prove that every mode survives in live levels.
