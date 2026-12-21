-- Compute payouts from the covered pockets of a single-zero wheel.
Games={spots={},red={},rouletteReturn=36/37}
local G=Games
for _,v in {1,3,5,7,9,12,14,16,18,19,21,23,25,27,30,32,34,36}do G.red[v]=true end
local function cover(key,n)
 local group=G.spots[key]
 if not group then
  group={numbers={},has={}}
  G.spots[key]=group
 end
 group.has[n]=true
 table.insert(group.numbers,n)
end
for n=0,36 do
 cover("n"..n,n)
 if n==0 then continue end
 local col=(n-1)%3
 local start=n-col
 cover("k"..(col+1),n)
 cover("d"..math.ceil(n/12),n)
 cover("t"..start,n)
 cover(G.red[n] and "red" or "black",n)
 cover(n%2==0 and "even" or "odd",n)
 cover(n>18 and "high" or "low",n)
 for _,base in {start-3,start}do if base>=1 and base<=33 then cover("x"..base,n)end end
 for _,base in {n-3,n}do
  if base>=1 and base<=33 then
   cover("h"..base,n)
   if col>0 then cover("c"..(base-1),n)end
   if col<2 then cover("c"..base,n)end
  end
 end
 if col>0 then cover("v"..(n-1),n)end
 if col<2 then cover("v"..n,n)end
end
for _,group in {"1","2","3","12","23","123"}do
 local key="z"..group
 cover(key,0)
 for digit in group:gmatch("%d")do cover(key,tonumber(digit))end
end
for _,spot in G.spots do spot.pays=36/#spot.numbers-1 end
function G.rouletteBack(bets,n)
 local amount=0
 for key,wager in bets do
  local group=G.spots[key]
  if group.has[n] then amount+=wager*(1+group.pays)end
 end
 return amount
end
function G.rouletteRisk(players)
 local due,paid,highest={},0,0
 for _,bets in players do
  for key,wager in bets do
   local group=G.spots[key]
   paid+=wager
   for _,n in group.numbers do
    due[n]=(due[n] or 0)+wager*(1+group.pays)
    highest=math.max(highest,due[n])
   end
  end
 end
 return math.max(0,highest-paid)
end
function G.rank(card)return 1+(card-1)%13 end
local function value(card)return math.min(10,G.rank(card))end
function G.total(cards)
 local sum,aces=0,0
 for _,card in cards do
  local v=value(card)
  sum+=v
  if v==1 then aces+=1 end
 end
 local soft=aces>0 and sum<=11
 return sum+(soft and 10 or 0),soft
end
function G.shoe(count,random)
 local rng=random or math.random
 local deck={}
 for i=1,count*52 do deck[i]=1+(i-1)%52 end
 local size=#deck
 while size>1 do
  local pos=rng(size)
  deck[size],deck[pos]=deck[pos],deck[size]
  size-=1
 end
 return deck
end
function G.blackjack(hand)return #hand.cards==2 and not hand.split and G.total(hand.cards)==21 end
function G.moves(h,all,rules)
 if h.done then return {}end
 local pair=#h.cards==2
 local split=false
 if pair and value(h.cards[1])==value(h.cards[2]) then
  if value(h.cards[1])==1 then split=not h.split else split=#all<rules.hands end
 end
 return {stand=true,hit=true,split=split,double=pair and (not h.split or rules.doubleAfterSplit)}
end
function G.play(seat,index,action,draw)
 local h=seat.hands[index]
 if action=="split"then
  local locked=G.rank(h.cards[1])==1
  local nextHand={cards={table.remove(h.cards)},split=true,bet=h.bet}
  h.split=true
  table.insert(seat.hands,index+1,nextHand)
  for _,item in {h,nextHand}do
   table.insert(item.cards,draw())
   item.done=(locked or G.total(item.cards)==21) or nil
  end
 elseif action=="hit" or action=="double"then
  if action=="double"then h.bet*=2 h.doubled=true h.done=true end
  table.insert(h.cards,draw())
 elseif action=="stand"then h.done=true end
 if G.total(h.cards)>=21 then h.done=true end
end
function G.dealerHits(cards,rule)
 local n,soft=G.total(cards)
 return n<17 or n==17 and soft and rule.hitSoft17
end
function G.handBack(h,dealer,rule)
 local score,house=G.total(h.cards),G.total(dealer)
 local natural=house==21 and #dealer==2
 if score>21 then return 0,"bust"end
 if G.blackjack(h)then
  if natural then return h.bet,"push"end
  return h.bet+math.floor(h.bet*rule.pays[1]/rule.pays[2]),"blackjack"
 end
 if natural then return 0,"lose"end
 if score==house then return h.bet,"push"end
 if house<=21 and score<house then return 0,"lose"end
 return 2*h.bet,"win"
end
function G.blackjackEdge(r)
 local adjustment=r.decks<=1 and 0 or r.decks==2 and .3 or r.decks<=5 and .38 or .42
 return adjustment+(1.5-r.pays[1]/r.pays[2])*4.53+(r.hitSoft17 and .22 or 0)+(r.doubleAfterSplit and 0 or .15)
end
function G.slotPays(line,rules)
 for i,r in rules do
  local function match(k)return r[k]=="any" or r[k]==line[k]end
  if match(1) and match(2) and match(3)then return r[4],i end
 end
 return 0,0
end
function G.slotOdds(reels,rules)
 local counts=table.create(#rules,0)
 local total,paid,wins=0,0,0
 local line={}
 local function enumerate(i)
  if i>3 then
   total+=1
   local amount,key=G.slotPays(line,rules)
   if key>0 then counts[key]+=1 wins+=1 paid+=amount end
   return
  end
  for _,symbol in reels[i]do line[i]=symbol enumerate(i+1)end
 end
 enumerate(1)
 for i,n in counts do counts[i]=n/total end
 return {hits=wins/total,back=paid/total,each=counts}
end
function G.wheelDraw(parts,random)
 local limits,sum={},0
 for i,prize in parts do sum+=prize.share or 1 limits[i]=sum end
 local draw=(random or math.random)()*sum
 for i,upper in limits do if draw<upper then return i end end
 return #parts
end
