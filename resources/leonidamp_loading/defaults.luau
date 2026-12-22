-- For a config.luau from an earlier version, which an update leaves as its owner made it: what has come since. A value
-- that is there always wins. Change config.luau, not this file.
local function fill(into,from)
 for key,value in from do
  if into[key]==nil then into[key]=value
  elseif type(value)=="table" and #value==0 and type(into[key])=="table"then fill(into[key],value)end
 end
end
for language,words in {
 en={
  gaveUp = "The server didn't finish loading for you. Try to join again, and tell its staff if it goes on.",
  late = "This takes longer than usual",
  failed = "Not loaded",
  tip = "Tip",
  stepCore = "Starting the city",
  stepServer = "Asking the server",
  stepCharacters = "Fetching your characters",
  tips = {
     "Press T to talk to those near you. A line that starts with / is a command.",
     "/me shows those nearby what your character does. /do says what can be seen or heard.",
     "/help lists the commands you may use.",
  },
 },
 fr={
  gaveUp = "Le serveur n'a pas fini de charger pour vous. Reconnectez-vous, et prévenez l'équipe si cela continue.",
  late = "C'est plus long que d'habitude",
  failed = "Chargement interrompu",
  tip = "Astuce",
  stepCore = "Démarrage de la ville",
  stepServer = "Réponse du serveur",
  stepCharacters = "Chargement de vos personnages",
  tips = {
     "Appuyez sur T pour parler à ceux qui sont autour. Une ligne qui commence par / est une commande.",
     "/me montre à ceux qui sont autour ce que fait votre personnage. /do dit ce qu'on peut voir ou entendre.",
     "/help donne la liste des commandes que vous pouvez utiliser.",
  },
 },
} do
 if Config.text[language]then fill(Config.text[language],words)end
end
if Config.name==nil then Config.name="LeonidaMP"end
