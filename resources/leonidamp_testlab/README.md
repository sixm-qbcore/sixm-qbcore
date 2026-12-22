# leonidamp_testlab

## Purpose

Three sample trials for `leonidamp_workbench`: one that shows a notice, one that gives and takes a bottle of water, one that fails on purpose. Copy `server.luau` into your own resource and write your own.

## Installation

Set `enabled = true` in `config.luau`, start `leonidamp_workbench`, then `start leonidamp_testlab`.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`. Without `leonidamp_workbench` it does nothing.

## Configuration

`enabled` and `permission`. Keep the permission equal to the workbench's.

## Commands

None.

## Key bindings

None.

## Exports

`runTrial(id, source, run)`, for the workbench. It checks the permission of `source` itself.

## Events

Sends `leonidamp:workbench:result`. Listens to `leonidamp:workbench:ready`.

## Persistence

None. A trial leaves nothing behind.

## Troubleshooting

No trials in the menu: one of the two is off, in its config or in the console.

## Testing

`node packaging/tests/leonidamp_simulation/resources/workbench.test.mjs`

## Performance

Nothing runs until a trial is chosen.
