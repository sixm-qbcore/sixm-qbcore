# leonidamp_taxi

Work for the job `taxi` on LeonidaMP servers. `/taxi` calls one, `/fares` shows drivers who waits, the meter runs while both sit in the
same vehicle, and the customer pays at the end. With no customer around, the game makes fares between the places of the map.
Needs `leonidamp_core`.

`leonidamp_quickmenu` has both in its menus while it runs: "Call a taxi" for everyone and "Fares" for drivers at work. It starts the
commands above, so there is nothing to register here.

Prices and every text are in `config.luau`. `restart leonidamp_taxi` after a change.
[Documentation](../../../third_party/rp/docs/addons/xel_taxi.md)
