# Lumix Pilot

An Android Geode mod prototype for Geometry Dash 2.2091.

## Current features

- Small floating **AI** button inside the level.
- In-game panel to toggle auto pilot, prediction path and auto retry.
- Forward path estimate rendered over gameplay.
- Hazard proximity analysis using the live game's hazard collision objects.
- Five timing candidates, evaluated between attempts with an upper-confidence-bound style selection.
- Automatic retry after death. In Practice Mode it asks the game to return to the current checkpoint; otherwise it restarts from the beginning.
- Android 32-bit and 64-bit builds through GitHub Actions.

## Build

The workflow at `.github/workflows/android.yml` uses Geode's build action and targets Geometry Dash 2.2091 via Geode SDK 6.1.0.

Open **Actions → Build Lumix Pilot (Android)** and download the `Lumix-Pilot-Android` artifact after a successful run. The artifact contains the installable `.geode` package.

## Important limitations

This is an experimental heuristic controller, not a proof-capable solver. The prediction line is an approximation based on the live player's current velocity and nearby hazards. It does not clone the complete Geometry Dash 2.2 simulation, so moving triggers, dual gameplay, teleport/dash interactions, complex gravity changes, custom mechanics and some platformer sections can defeat it.

Timing candidates are compared across real attempts. They are not five exact parallel simulations of the game. Rollback uses the game's own Practice Mode checkpoint behavior; in normal mode the retry starts the level again. There is no arbitrary rewind of every internal game object.

The first build must pass GitHub Actions and then be installed and tested on an Android device before it can be called verified.
