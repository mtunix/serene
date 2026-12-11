# Flights

`Flight.lua` tells how long a flight takes: a band of glass under the top bar while you fly, and the time in the flight map's tooltips. `FlightTimes.lua` holds classic's flight times for the routes you haven't flown yet. It is switched by `flight`, live.

## The flight map

The flight map on this client is classic's `TaxiFrame`: a button per flight point (`TaxiButton1…n`, its id the map's slot), its tooltip drawn by `TaxiNodeOnButtonEnter` ([forever-client.md](forever-client.md#the-games-frames)). A slot is not a flight point: it numbers the points on this map, this time. The point itself is named by the game's own id, the `nodeID` of `C_TaxiMap.GetAllTaxiNodes(uiMapID)`, whose entries carry the slot (`slotIndex`) too. `Ids` asks for the map `GetTaxiMapID` gives, then for the continent above where you stand, and keeps the first answer with ids.

A destination is reached by a route: the points the flight passes, which depend on those you know. `Path` reads it from the map: `GetNumRoutes(slot)` hops, each from `TaxiGetNodeSlot(slot, hop, true)` to `TaxiGetNodeSlot(slot, hop, false)`. `Read` turns every reachable destination into `{ name, points, key, byName }`: the points by id, or by name (`TaxiNodeName`) when a point has no id, and `key` the points joined by ">" (`"7>6>2>5"`, or `"Menethil Harbor>Ironforge"`). The map fills in a moment after `TAXIMAP_OPENED`, so it is read then and 0.1, 0.5 and 1.5 seconds later; a read that finds nothing keeps the last one.

Each `TaxiButton` gets a hook on `OnEnter` once (`HookButtons`; the game makes them as the map needs them). It adds a line under the game's: "flight 2:31" for a route you flew, "about 2:31" for a sum of hops, "not flown yet: timed this time" when a hop is known by neither.

## The times

`SereneDB.flightTimes` (`ns.STATE`) holds a route's time by its key: `{ s = seconds, n = flights }`. A flight is learned as the route it was, from take-off to landing, as the average of its last flights (`KEEP`, ten: a new flight weighs a tenth once there are ten). A route's time is not the sum of its hops: the flight doesn't land in between, so it is shorter.

`Estimate` gives a route's time and how it is known: the route's own time ("flown"), else the sum of its hops ("hops"), each hop its own learned time or classic's (`ns.FlightTimes[from][to]`, by id, so a client without ids has none). Nil when a hop is known by neither: points only this realm has, such as Farholde Keep.

`FlightTimes.lua` is InFlight's `global_classic` table (MIT; the notice is in the file), one line per flight point: the points flown to from it, and the seconds. Classic's single hops match the times measured on Forever to the second.

## A flight

`TakeTaxiNode` is hooked: the destination taken waits in `chosen` for at most `CHOSEN_FOR` (15) seconds for the flight to start. `Tick`, an `OnUpdate` running only while something waits or flies, looks every `TICK` (0.25) seconds at `UnitOnTaxi("player")`: up, the flight starts (`Depart`, with the estimate taken then); down, it ends (`Arrive`). A flight is learned only when it took between `SHORTEST` (8) and `LONGEST` (3600) seconds and no loading screen came in between (`PLAYER_ENTERING_WORLD` neither a login nor a reload).

The flight under way is kept in `SereneDB.flightNow` (`ns.STATE`, set and let go with it by `Fly`), so a `/reload` on a flight doesn't lose it: on `PLAYER_ENTERING_WORLD` with `isReloadingUi`, while `UnitOnTaxi` still says you fly, `Resume` takes it up as it was. `GetTime()` counts on through a reload, so its start still holds, the time left is exact and the flight is learned at landing as any other. At a login the saved flight is let go: `GetTime()` counted on while you were away too.

The band, `SereneFlight`, is the top bar's glass (`ns.Band`): dark in the middle, fading out at both ends, a fine gold rule along its foot. It says where you fly and the time left in gold ("Ironforge · 1:12"), or "first flight" counting up with no estimate, and is only as wide as that, never narrowing as the digits change. The rule is the flight: lit in full gold from the left as far as you have flown, with a short upright mark in gold (`GOAL`, 4px) at its right end, where the lit part will stop, since the rule itself fades out there. A first flight has no end to mark.

Where it sits is `flightAt`. With `"top"` (the default) it hangs under `SereneTopBar`, a child of it, so it fades and moves with it. The menu's words (`SereneMenuBar`, MenuBar.lua) come in under the top bar by fading, not by moving; the band slides down by their height times their alpha (`Place`, every frame of the flight), so it goes down as they fade in and back up as they fade away, in their rhythm. While it shows, `ns.FlightOnTop` tells `ns.TopNeeded` to keep the top bar in view ([shell.md](shell.md#topbarlua)), and the top bar ignores its parent's alpha, so rest mode, which fades `UIParent` on a long flight ([shell.md](shell.md#modeslua)), leaves the bar and the band in sight; on landing the top bar rests with the rest again. With `"cast"`, or the top bar off, it sits on the player's cast bar (`PlayerCastingBarFrame`, nothing is cast on a flight), or above the middle of the screen's foot without one, ignoring its parent's alpha itself.

## Debugging

`/serene debug` prints a line: on or off, the last map's destinations and how many were read by id or by name, how many ids the client gives now, the routes learned, and the flight under way with its key and estimate; then one line per destination of the last map with its key and time. Ids by name on a map means `C_TaxiMap` gave nothing for the maps asked: no classic times on that map.
