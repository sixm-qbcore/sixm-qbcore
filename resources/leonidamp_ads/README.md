# leonidamp_ads

Small ads for LeonidaMP servers. Needs `leonidamp_core`.

`/ad <text>` places a paid personal ad in chat. Use `/companyad <text>` for a company ad paid from its account.
`/ads` shows recent ads and lets staff remove them.

The standard RP preset reserves `/announce` for admin broadcasts and scheduled restart warnings.
On a standalone server without the stock `moderation` resource, set `legacyAnnounce = true`
to use the former `/announce` spelling for company ads. Restart `leonidamp_ads` after a change.

Settings are in `config.luau`.
[Documentation](../../../third_party/rp/docs/addons/xel_ads.md)

## Changes since 0.4.2

- The Ads app takes any phone of `leonidamp_phone`, not only the item `phone`.
