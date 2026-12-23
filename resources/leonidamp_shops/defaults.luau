-- For a config.luau from an earlier version, which an update leaves as its owner made it: what has come since. A value
-- that is there always wins. Change config.luau, not this file.
local function fill(into,from)
 for key,value in from do
  if into[key]==nil then into[key]=value
  elseif type(value)=="table" and #value==0 and type(into[key])=="table"then fill(into[key],value)end
 end
end
fill(Config.dealership,{
 sale={grade=0,reach=4,margins={0,5,10,20},wait=60,pause=60,command="offer"},
 spotRoom=3.5,
})
-- The materials and tools of leonidamp_craftbench, at the prices of config.luau. An item that no resource
-- has registered isn't on the shelf.
if Config.materials==nil then Config.materials=true end
if Config.materials and Config.stock.hardware then
 local sold={}
 for _,stock in Config.stock do for _,line in stock.items or {} do sold[line.name]=true end end
 for _,line in {
  {name="scrap",price=20},{name="craft_timber",price=14},{name="craft_cloth",price=9},{name="craft_fixings",price=4},
  {name="craft_wiring",price=12},{name="craft_toolset",price=120,max=1},{name="craft_sewingkit",price=40,max=1},{name="craft_pan",price=55,max=1},
 } do
  if not sold[line.name] then table.insert(Config.stock.hardware.items,line)end
 end
 Config.materials=false -- they are listed now, as in the config.luau that ships
end
for language,words in {
 en={
  sellBeside = "Offer it to the person beside you",
  nobodyBeside = "There is no customer beside you.",
  listPrice = "At list price",
  listPlus = "List price and {percent}%",
  offerTo = "An offer for {name}",
  offerFrom = "{name} offers you this vehicle.",
  offered = "{name} has your offer.",
  offerArrived = "{name} offers you the {label} for {price}. See it at the counter, or type /{command}.",
  offerNo = "No, thanks",
  offerSure = "Pay {price} for the {label}?",
  offerNone = "Nobody has an offer for you.",
  offerPending = "{name} still has an offer to answer.",
  offerWait = "{name} said no a moment ago. Give them some time.",
  helpOffer = "See what a car dealer offers you",
  offerRefused = "No deal with {name}.",
  offerOff = "The offer no longer stands.",
  offerPaid = "{name} paid {price} for the {label}.",
  soldOut = "They don't have that any more.",
  unable = "You can't do that in your state.",
 },
 fr={
  sellBeside = "Proposer à la personne près de vous",
  nobodyBeside = "Aucun client près de vous.",
  listPrice = "Au prix affiché",
  listPlus = "Prix affiché et {percent} %",
  offerTo = "Une offre pour {name}",
  offerFrom = "{name} vous propose ce véhicule.",
  offered = "{name} a reçu votre offre.",
  offerArrived = "{name} vous propose le véhicule {label} pour {price}. Voyez au comptoir, ou tapez /{command}.",
  offerNo = "Non merci",
  offerSure = "Payer {price} pour le véhicule {label} ?",
  offerNone = "Personne ne vous propose rien.",
  offerPending = "{name} n'a pas encore répondu à une offre.",
  offerWait = "{name} vient de refuser. Laissez passer un moment.",
  helpOffer = "Voir ce qu'un vendeur de voitures vous propose",
  offerRefused = "Pas d'accord avec {name}.",
  offerOff = "L'offre ne tient plus.",
  offerPaid = "{name} a payé {price} pour le véhicule {label}.",
  soldOut = "Il n'y en a plus.",
  unable = "Vous ne pouvez pas faire ça dans votre état.",
 },
} do
 if Config.text[language]then fill(Config.text[language],words)end
end
