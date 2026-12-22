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
  unable = "You can't do that in your state.",
 },
 fr={
  unable = "Vous ne pouvez pas faire ça dans votre état.",
 },
} do
 if Config.text[language]then fill(Config.text[language],words)end
end
