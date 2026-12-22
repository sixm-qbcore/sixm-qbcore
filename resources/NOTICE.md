# LeonidaMP RP source notice

The original vendored source pin is `654870f077623d5339d8d2eb759dc353cc093216`.
The adapted resources include subsequent changes reviewed from
`50ebe713f80334a4385612ca56fb92a9945e2ee8` to the upstream 1.0.0 release
`717583ac2eda65edc66526316c2242232c9f370b` and through
`6413af7d0c0fb134ad3c7b8d7d606f339bbd71db`.
The upstream 1.1.0 release
`84750049091bd86f99dfefd19fcbc5c56f82f8b6` was reviewed for the resources
listed under Local changes. The upstream development branch was reviewed at
`755da014a896043d2b17bcdb934740a15de6359f`.

The RP framework is licensed under `LGPL-3.0-or-later`. See the accompanying
LICENSE and retained notices. The headless test player links the matching
vendored network library and is licensed under `GPL-3.0-or-later`.
See LICENSE.GPL.

## Local changes

The installer, SDK and tests use `resources/leonidamp/` at the repository
root. The branded core, SDK, native ground resource and host recipe retain
version 0.4.2 for build 196, protocol 11. The other resource manifests
track upstream 1.0.0. The original vendored resources remain a reference.

Local patches adapt resource names, scripts, events, commands and database
objects. The core reads health locally for the optional HUD bar. One
native ground resource manages all six dropped-item slots.

Ten resources were added after the review of upstream 1.1.0: arsenal,
backpacks, carstorage, gatekeeper, greenhouse, heists, incidents,
quickmenu, testlab and workbench. They use names, texts and item ids of
their own. A file adapted from upstream states this in its first line. The
LeonidaMP core includes revised inventory exchange checks, throwable
accounting, character weapon cleanup, restraint and departure checks,
logout handling and HUD layout changes. The database schema and network
protocol are unchanged.

The staff resource carries its own AGPL-3.0-or-later terms. Retain
leonidamp_staff/LICENSE.txt and NOTICE.txt and provide network users
with access to the corresponding source for the deployed version.

## Upgrading from the upstream package

Stop the server, back up its configuration, identity, resources and data,
and test the migration on a disposable copy. Archive the previous resource
folders outside discovery. Retain custom settings, bug reports, job center
applications and casino debts. Follow `docs/getting-started/updating.md`
in the RP source tree for the store migration steps.

With PostgreSQL, first run
`psql -X -v ON_ERROR_STOP=1 -f tools/migrate-postgres.sql` against the
existing database as its role administrator. For SQLite the installer
converts copies of the core, fuel, bills and farm databases, including
committed WAL data. The originals remain available for rollback. Run
`node tools/install.mjs <server-data-folder>` from `third_party/rp`.
Fresh installations do not need a database migration.

## Testing

From `third_party/rp`, set `LUAU` and `LUAU_COMPILE` to the corresponding
Luau executables and run `npm test` for the offline checks. For the dedicated
server suites, build `tests/client` with `cargo build --release --locked`.
Use the local release server as `SIXM_SERVER` and its stock resource folder
as `SIXM_RESOURCES`. `LEONIDAMP_TEST_POSTGRES` optionally selects a
disposable PostgreSQL test instance.

Supply a dedicated test key through `SIXM_SERVER_KEY` and allow license
heartbeats to <https://sixm.run> before running `npm run test:server`.
This applies even on loopback. The offline suites need no key.

## Data credits

Vehicle and character identifiers come from ACDevkit/Kerosene (MIT).
Landmark positions use the [community map contributors' data](https://github.com/ACDevkit/Kerosene/blob/main/data/locations.txt)
under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The configuration
records the coordinate rounding, grouping and other adjustments.
Clothing and mechanic part names come from the NotHGM community hash
database (MIT). The bundled fonts retain their SIL Open Font License files.

For the origins, licensing and model identifiers in the native ground object
resource, see `leonidamp_ground/LICENSE-ground.txt` in the installed resource tree.

## Source offer

Recipients of a binary distribution may obtain its complete corresponding
source, including local modifications and the scripts used to build and
install it, free of charge from the distributor. The distributor will
provide source access details alongside each binary release.
