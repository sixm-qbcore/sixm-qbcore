# leonidamp_bills

Bills for LeonidaMP servers. `/bill` gives one to someone near, for the company of who writes it. `/bills` lists the unpaid ones, to
pay or to cancel. Needs `leonidamp_core`.

`Config.jobs` has a line for each job that writes bills: `max` is its largest bill (a car dealer's is 1,000,000, to sell a car with
one), and `menu = false` takes the line to write one out of `leonidamp_quickmenu` and the phone. The bills in the phone open
with any phone `leonidamp_phone` knows.

While `leonidamp_spotlight` runs, those who may write bills find **Write a bill** on the person they look at.

Who may write them and up to how much is in `config.luau`, with every text. `restart leonidamp_bills` after a change.
## Changes since 0.4.2

An update leaves your `config.luau` alone.

- A car dealer's largest bill is 1,000,000 in the new file, 20,000 before. Yours stays what it was: to sell cars with a bill, set
  `cardealer = { max = 1000000, share = 5 }` in `Config.jobs`.
- New for each job: `menu = false` hides the line to write a bill. Without it the line shows, as before.
- The bills in the phone open with any phone of `leonidamp_phone`.

[Documentation](../../../third_party/rp/docs/addons/xel_bills.md)
