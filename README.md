# Touchdown

A World of Warcraft add-on for the **WoW Forever** client. It shows the time of each flight on the flight map, and a countdown while you fly.

```
Flight time: ~4:02
```

```
Ironforge, Dun Morogh  ~3:41
```

## What it does

- **On the flight map.** Point at a destination. Its tooltip gets a line with the time of the flight.
- **In flight.** A small box at the top of the screen shows the destination and the time that remains. It goes away when you land.
- **Estimate, then exact.** A time with `~` is an estimate from the flight paths of the game. When you land, the add-on keeps the time that the flight took. From then on, that flight shows its measured time, with no `~`, for each character on the account.
- **Reload.** A `/reload` in flight continues the countdown.

There are no options and no commands.

## Install

The add-on folder must have the name `Touchdown`.

### With the script (macOS, Linux)

```sh
curl -fsSL https://raw.githubusercontent.com/cody-dot-js/wow-forever-touchdown-addon/main/install.sh | sh
```

If the game is not in `/Applications/World of Warcraft`, clone the repository and give the path:

```sh
./install.sh "/path/to/World of Warcraft"
```

Run the script again to update.

### With git

macOS:

```sh
git clone https://github.com/cody-dot-js/wow-forever-touchdown-addon.git \
  "/Applications/World of Warcraft/_forever_/Interface/AddOns/Touchdown"
```

Windows (PowerShell):

```powershell
git clone https://github.com/cody-dot-js/wow-forever-touchdown-addon.git `
  "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\Touchdown"
```

To update, run `git pull` in that folder.

### By hand

1. On GitHub, select **Code**, then **Download ZIP**.
2. Extract the ZIP.
3. Rename the folder from `wow-forever-touchdown-addon-main` to `Touchdown`.
4. Move it into `World of Warcraft/_forever_/Interface/AddOns/`.

### Then

1. Start the game again. A `/reload` does not find a new add-on.
2. In the add-on list, enable **Touchdown**.
3. Talk to a flight master.

Coding agents: see [AGENTS.md](AGENTS.md).

## How it works

The game has no API for the time of a flight. The add-on has two sources:

1. **Estimates.** `Data.lua` has a time for each direct flight. `tools/build_data.py` makes it from the client tables: the length of each flight path at 32 yards for each second, plus the stops on the path.
2. **Measured times.** The add-on measures each flight that you make, from takeoff to landing, and keeps the time in the saved variable `TouchdownDB`.

The game gives the route to the destination under the cursor as a list of direct flights (`GetNumRoutes`, `TaxiGetNodeSlot`). The time of a flight is its measured time. If there is none, it is the sum of its direct flights, each with its measured time or its estimate, and shows as an estimate.

The tooltip line comes from a hook on the `OnShow` script of the game tooltip. While the flight map is open, a tooltip whose first line is the name of a destination gets the line. This does not depend on the window that shows the flight map.

A hook on `TakeTaxiNode` starts the countdown box. The box looks at `UnitOnTaxi` 10 times each second, and writes its text one time each second.

## Limits

- **Estimates are not exact.** The server can fly at a different speed, and a route of many flights cuts the corners where two flights join. Fly a route one time to get its exact time.
- **A flight with no estimate.** The tooltip shows no time, and the box counts up. After the landing, the flight has a time.
- **The box does not move.** It is at the top centre of the screen.
- **English text.** The words "Flight time" are in English.
- **Client.** The API names are from build 1.60.1.71139. If a patch removes them, the add-on prints one line in chat and shows no times.

## Files

| File | Purpose |
| --- | --- |
| `Touchdown.toc` | The add-on manifest. |
| `Data.lua` | Generated. The estimate for each direct flight. |
| `Core.lua` | The pure core: the time of a route, the texts. It does not touch the game API. |
| `Touchdown.lua` | The edges: reads the flight map, adds the tooltip line, owns the box, and saves measured times. |
| `tools/build_data.py` | Builds `Data.lua` from the client tables. |
| `tools/package.sh` | Builds and validates the release zip. |
| `tests/` | The tests. Not part of the release zip. |

## Tests

```sh
luajit tests/run.lua
```

This needs [LuaJIT](https://luajit.org/) or Lua 5.1.

| File | What it proves |
| --- | --- |
| `tests/core_test.lua` | The pure functions give correct results. |
| `tests/data_test.lua` | Each entry of `Data.lua` is a flight between two flight points, with a time that a flight can have. |
| `tests/addon_test.lua` | The full add-on runs on a fake game API (`tests/fake_game.lua`). It checks the tooltip line and the countdown that a player sees, and the times that the add-on saves. |

The fake game API uses strict globals: a read or a write of an undefined global is an error. An unknown frame method is an error too.

The tests cannot prove that the estimates agree with the server, or that the box is in a good place on the screen. A check in the game is still necessary.

CI runs the tests and builds the release zip for each push.

## Data

```sh
python3 tools/build_data.py
```

This downloads the `TaxiPath` and `TaxiPathNode` tables of the client build from [wago.tools](https://wago.tools) and writes `Data.lua`. It needs only the Python standard library. Run it after a game patch, then run the tests.

## Release

```sh
tools/package.sh
```

This writes `dist/Touchdown-<version>.zip` from the last commit. To publish a release, set `## Version:` in `Touchdown.toc`, commit, and push a tag `v<version>`.

## Design rules

- **Pure core, effects at the edges.** The arithmetic and the texts are in `Core.lua` as functions of their arguments. `Touchdown.lua` calls them.
- **Keep the hot path lean.** One frame has an `OnUpdate` script. It is shown only from the click on a destination to the landing. In flight it makes one text each second.
- **Derive, don't sync.** The time of a route comes from its direct flights each time. The add-on keeps only the times that it measured.
- **Validate at the boundary.** Saved data or a game value with a wrong shape gives no time and no error.
- **Write less code.** No libraries, no options, no slash command. About 4 KB of data.
- **Prove it works.** Tests check what a player sees, and each test can fail.

## Legal

The code has the MIT license. World of Warcraft and its data are the property of Blizzard Entertainment. This add-on is not affiliated with Blizzard Entertainment.
