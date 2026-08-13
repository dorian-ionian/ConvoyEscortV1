# ConvoyEscortV1 — payload escort for UT2004

Team 0 (ATTACK) escorts a giant energy convoy across the map to the enemy
base. Team 1 (DEFEND) must destroy it before it arrives. Best-of-N
rounds, endless matchups.

## How it plays

- **The convoy moves itself** along a straight route between the two
  base clusters (derived from the map's player starts — any map works).
- **Attackers repair it**: stand within `RepairRange` and it heals
  `RepairRate` HP per second.
- **Defenders slow it**: while any defender is within `DefenderStopRange`
  the convoy crawls at `SlowFactor` speed.
- **Defenders destroy it** by shooting it (it's a projectile target).
  Attackers' fire passes through harmlessly.
- Rounds end when the convoy arrives (attackers win), it's destroyed
  (defenders win), or time expires (progress > 50% = attackers win).
- Role announcement + integrity announcements at 75/50/25%.

## Running

```
ucc server ONS-Torlan?game=ConvoyEscortV1.ConvoyEscortGame -ini=UT2004ConvoyEscort.ini
```

or `RunServerConvoyEscort.bat` (auto-restarts on crash).

## Configuration (System\ConvoyEscortV1.ini)

`[ConvoyEscortV1.ConvoyEscortGame]` — round length, convoy HP/speed,
repair rate/range, defender slowdown, best-of-N.

URL options: `?RoundTimeLimit=`, `?RoundsPerMatch=`, `?ConvoyHealth=`,
`?TimeLimit=`.

## Notes & v1 limitations

- The convoy is a white energy orb with a green light (no custom mesh).
- Roles are fixed per matchup: team 0 always attacks. Team balance is
  the stock team bot balancing.
- Bots play on both teams and work (attackers auto-repair by standing
  near, defenders shoot it).
- No custom HUD: integrity is announced via center messages.
