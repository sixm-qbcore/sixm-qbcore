-- For a config.luau from an earlier version, which an update leaves as its owner made it: what has come since. A value
-- that is there always wins. Change config.luau, not this file.
local function fill(into,from)
 for key,value in from do
  if into[key]==nil then into[key]=value
  elseif type(value)=="table" and #value==0 and type(into[key])=="table"then fill(into[key],value)end
 end
end
fill(Config,{
 cuffs={controls=true,walk=true,pose=false,alone={minutes=10,metres=60}},
 search={consent=true,pause=10},
 lead={command="lead",grade=0,lost=8},
})
for language,words in {
 en={
  helpLead = "Lead someone in handcuffs, or let go of them (police)",
  leading = "You lead {name}. The same command lets go.",
  youAreLed = "{officer} leads you along.",
  leadEnded = "You let go of {name}.",
  leadLost = "You no longer lead {name}: {why}.",
  youWalkAlone = "Nobody leads you any more.",
  leadNobody = "Nobody in handcuffs is close enough.",
  leadCuffsFirst = "{name} has to be in handcuffs, and on their feet.",
  leadOnFoot = "Both of you have to be on foot.",
  leadOver = { gone = "one of you has left", duty = "you are off duty", unable = "you can't right now", free = "their hands are free", down = "they are down", vehicle = "a vehicle", far = "too far apart", old = "their game can't do that", },
  cuffsLoose = "There has been no police around for a while. You slip out of the handcuffs.",
  searchTitle = "Search",
  searchBag = "{name} wears a bag. Look inside?",
  bagRefused = "The bag of {name} can't be opened now.",
  searchText = "{name} asks to search you and may take what you carry. Do you agree?",
  searchAsked = "{name} has been asked.",
  searchRefused = "{name} doesn't agree to a search.",
  armouryUsed = "You have had your share. More in {hours} h {minutes} min.",
  wounds = "Wounds: {list}.",
  bleeds = "{part} (bleeding)",
  parts = { head = "head", chest = "chest", left_arm = "left arm", right_arm = "right arm", left_leg = "left leg", right_leg = "right leg" },
  callTitle = "Call for help",
  downTitle = "Someone is down",
 },
 fr={
  helpLead = "Emmener quelqu'un de menotté, ou le lâcher (police)",
  leading = "Vous emmenez {name}. La même commande pour lâcher.",
  youAreLed = "{officer} vous emmène.",
  leadEnded = "Vous lâchez {name}.",
  leadLost = "Vous n'emmenez plus {name} : {why}.",
  youWalkAlone = "Plus personne ne vous emmène.",
  leadNobody = "Personne de menotté n'est assez près.",
  leadCuffsFirst = "{name} doit être menotté et debout.",
  leadOnFoot = "Vous devez être à pied tous les deux.",
  leadOver = { gone = "l'un de vous est parti", duty = "vous n'êtes plus en service", unable = "vous ne pouvez pas", free = "ses mains sont libres", down = "cette personne est à terre", vehicle = "un véhicule", far = "trop loin l'un de l'autre", old = "son jeu ne sait pas le faire", },
  cuffsLoose = "Aucune police dans les parages depuis un moment. Vous vous libérez des menottes.",
  searchTitle = "Fouille",
  searchBag = "{name} porte un sac. Regarder dedans ?",
  bagRefused = "Le sac de {name} ne s'ouvre pas pour l'instant.",
  searchText = "{name} demande à vous fouiller et pourra prendre ce que vous portez. Vous acceptez ?",
  searchAsked = "La question est posée à {name}.",
  searchRefused = "{name} refuse la fouille.",
  armouryUsed = "Vous avez eu votre part. Encore dans {hours} h {minutes} min.",
  wounds = "Blessures : {list}.",
  bleeds = "{part} (saigne)",
  parts = { head = "tête", chest = "torse", left_arm = "bras gauche", right_arm = "bras droit", left_leg = "jambe gauche", right_leg = "jambe droite" },
  callTitle = "Appel à l'aide",
  downTitle = "Quelqu'un est à terre",
 },
} do
 if Config.text[language]then fill(Config.text[language],words)end
end
