# Forever Interrupts

WoW Forever addon (Interface 16001) that shows every spell cast by the mobs you are fighting in a compact grid, in the style of Decursive: one square per enemy, with the spell icon and the mob name. Clicking a square casts a valid interrupt of your class on that mob.

Status: early development. See [docs/planejamento.md](docs/planejamento.md) for the plan (in Portuguese).

## Development

- Tests (Lua 5.1, from the repository root): `lua5.1 tests/run.lua`, or `sh tests/run.sh` in WSL.
- Link the addon into the game for local testing: `powershell -ExecutionPolicy Bypass -File tools\link-addon.ps1`, then `/reload`.
- In game, `/fint probe` records for 60 seconds what the client exposes about enemy casts and prints a summary.

## License

MIT. No code or art from Decursive is used; it is only a visual and workflow reference.
