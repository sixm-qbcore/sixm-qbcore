-- What a look is, for both sides. A look is kept as {part = hash}: face is the head, the other parts
-- are those of looks.luau. Nothing in it is trusted before Pieces.checked has read it.

Pieces = {}

-- The tabs of the screen, and what each has. `none`: it can be left out.
Pieces.tabs = {
	{ id = "face", icon = "face", focus = "face", parts = { "face" } },
	{ id = "skin", icon = "skin", focus = "face", parts = { "skin" } },
	{ id = "hair", icon = "hair", focus = "face", parts = { "hair", "haircolor", "brows", "browscolor" } },
	{ id = "beard", icon = "beard", focus = "face", parts = { "beard", "beardcolor" } },
	{ id = "makeup", icon = "makeup", focus = "face", parts = { "lips", "liner", "shadow", "blush" }, only = "f" },
	{ id = "body", icon = "body", focus = "body", light = true, parts = { "weight", "muscle", "shoulders", "chest", "lift", "belly", "arms", "forearms", "hips", "butt", "thighs", "calves" } },
	{ id = "tattoos", icon = "tattoo", focus = "body", light = true, short = true, parts = { "tattooneck", "tattooleft", "tattooright", "tattoohandl", "tattoohandr", "tattoochest", "tattooback", "tattoolegl", "tattoolegr" } },
	{ id = "outfit", icon = "outfit", focus = "body", parts = { "top", "jacket", "dress", "legs", "shoes", "gloves" } },
	{ id = "extras", icon = "extras", focus = "face", short = true, parts = { "hat", "glasses", "mask", "neck", "piercing", "watch", "bracelet", "ring", "nails", "toenails" } },
}
-- Where a part is on somebody: how far they turn for it to be seen, in degrees.
Pieces.side = { tattooback = 180, tattooleft = -65, tattoohandl = -65, tattooright = 65, tattoohandr = 65, tattoolegl = -20, tattoolegr = 20 }
function Pieces.sideOf(sex,key,hash)
 if Pieces.side[key] then return Looks[sex].sides[hash or ""] or Pieces.side[key] end
end
-- Worn instead of their clothes while the body and tattoos are chosen, so that these can be seen.
local LIGHT = {
	m = { legs = "8303b5e0", shoes = "a7fbf1d5" },
	f = { top = "056aadfa", legs = "3aa10747", shoes = "56e9bac8" },
}
-- Jackets that take the place of a one-piece: worn together, nothing is left of it. One or the other.
local ALONE = { ["2a91a8d5"] = true, ["1d4a0e4a"] = true, ["2b98aae7"] = true, ["72a6b902"] = true, ["47656280"] = true, ["8e427039"] = true }
-- What is bought in a clothes shop.
Pieces.garments = { "top", "jacket", "dress", "legs", "shoes", "gloves", "hat", "glasses", "mask", "neck", "piercing", "watch", "bracelet", "ring" }
-- Seen on the hands, not on the head.
Pieces.low = { watch = true, bracelet = true, ring = true, nails = true, toenails = true }
Pieces.kind = { skin = "tones", haircolor = "tones", browscolor = "tones", beardcolor = "tones", weight = "steps", muscle = "steps" }
-- A part of the body made bigger or smaller by itself. Without one it is as weight and muscle make it.
local SHAPES = { "shoulders", "chest", "lift", "belly", "arms", "forearms", "hips", "butt", "thighs", "calves" }
for _, part in SHAPES do
	Pieces.kind[part] = "steps"
end
local OPTIONAL = { jacket = true, dress = true, gloves = true, hat = true, glasses = true, mask = true, neck = true, piercing = true, watch = true, bracelet = true, ring = true, nails = true, toenails = true, hair = true, beard = true, lips = true, liner = true, shadow = true, blush = true }
for _, part in SHAPES do
	OPTIONAL[part] = true
end
local NEEDED = { "haircolor", "brows", "browscolor", "top", "legs", "shoes" }


local index={}
function Pieces.optional(key)return key:sub(1,6)=="tattoo" or OPTIONAL[key]==true end
function Pieces.hash(v)
 if type(v)=="string" then return string.sub(v,1,8)end
 return v[1]
end
function Pieces.model(sex)return Looks[sex].model end
for sex,source in Looks do
 local idx={faces={},valid={}}
 index[sex]=idx
 for _,face in source.faces do idx.faces[face[1]]=face end
 for key,options in source.parts do
  local accepted={}
  idx.valid[key]=accepted
  for _,value in options do
   local raw=type(value)=="string" and value or value[1]
   for hash in string.gmatch(raw,"%x+")do accepted[hash]=true end
  end
 end
 local base=source.faces[1]
 local preset={face=base[1],skin=base[7],hair=Pieces.hash(source.parts.hair[1])}
 for _,key in NEEDED do
  local options=source.parts[key]
  if options then preset[key]=Pieces.hash(options[1])end
 end
 if source.parts.beardcolor then preset.beardcolor=Pieces.hash(source.parts.beardcolor[1])end
 for _,key in {"weight","muscle"} do
  local options=source.parts[key]
  if options then preset[key]=Pieces.hash(options[(#options+1)//2])end
 end
 idx.preset=preset
end
-- Every piece of a part: {[hash] = true}.
function Pieces.of(sex,key)return index[sex].valid[key] or {} end
function Pieces.first(sex)return table.clone(index[sex].preset)end
function Pieces.checked(sex,input,blocked,last)
 local result=Pieces.first(sex)
 if type(input)~="table" then return result end
 local idx=index[sex]
 local function allowed(value)return type(value)=="string" and not (blocked and blocked[value])end
 local face=allowed(input.face) and idx.faces[input.face]
 if face then result.face=input.face result.skin=face[7]end
 for key,choices in idx.valid do
  local hash=input[key]
  if allowed(hash) and choices[hash] then result[key]=hash
  elseif Pieces.optional(key) then result[key]=nil end
 end
 if result.dress and ALONE[result.jacket]then
  if last=="dress" then result.jacket=nil else result.dress=nil end
 end
 return result
end
function Pieces.light(sex,input)
 local copy=table.clone(input)
 for _,k in {"top","jacket","dress","legs","shoes","gloves"} do copy[k]=LIGHT[sex][k]end
 return copy
end
function Pieces.list(sex,input)
 local result,seen={},{}
 local source=Looks[sex]
 local function include(value)
  if not value or seen[value] then return end
  seen[value]=true
  local state=source.states[value]
  table.insert(result,state and value..":"..state or value)
 end
 local face=index[sex].faces[input.face]
 for n=1,6 do include(face[n])end
 for _,set in {source.under,source.lashes}do for _,hash in set do include(hash)end end
 for key,value in input do
  if key=="face" or (key=="beardcolor" and not input.beard)then continue end
  if input.dress and (key=="top" or key=="legs")then continue end
  include(value)
 end
 return result
end
function Pieces.stock(sex,names,blocked)
 local source=Looks[sex]
 local result,chunk,total={},{},0
 for _,name in names do
  local values=name=="face" and source.faces or source.parts[name]
  if not values or #values==0 then continue end
  local encoded={}
  for i,value in values do
   local hash=Pieces.hash(value)
   if blocked and blocked[hash]then encoded[i]=""
   elseif type(value)=="string" then encoded[i]=value
   elseif name=="face" then encoded[i]=hash..";;"..value[8]
   else encoded[i]=hash..";"..value[2]end
  end
  local data=table.concat(encoded,"|")
  if total>0 and total+#data>24000 then
   table.insert(result,chunk)
   chunk,total={},0
  end
  chunk[name]=data
  total+=24+#data
 end
 if total>0 then table.insert(result,chunk)end
 return result
end
