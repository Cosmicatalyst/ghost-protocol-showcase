# Ghost Protocol

A multiplayer tactical shooter prototype for Roblox. Players are private
military contractors operating out of a shared HQ.

## Concept

- HQ (shared social hub) - weapon customisation, purchases, teams, contracts
- Missions - deployed maps with objective logic and PvP combat
- Progression - money and reputation unlock equipment and attachments

## Current scope (honest)

Implemented here:
- Server-authoritative economy with DataStore persistence
- Weapon stat table and fire-validation pipeline
- Client weapon controller stub (input, recoil placeholder, hit feedback hook)

Not implemented:
- HQ model, shop UI, contract board
- Mission maps, spawn logic, objectives
- Gadgets (smokes, flashes, breaching charges)
- Recoil recovery curves, animation, sound design
- Anti-exploit hardening beyond cooldown / ammo / range checks

Gunplay feel is iterative tuning inside Roblox Studio. Phantom Forces is the
best public reference for the client/server pattern used below.

## Architecture

| Service | Runs on | Responsibility |
|---|---|---|
| EconomyService | Server | Money, reputation, ownership, saving |
| WeaponService | Server | Ammo, cooldown, raycast, damage |
| WeaponController | Client | Input, camera recoil, sound, hitmarker |

Rule: the client never decides damage. It asks, the server validates, then
the result applies.
