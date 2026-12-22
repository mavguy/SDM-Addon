-- PunchText.lua. Each day is three original sentences and 150 ASCII characters.
-- Keep this order stable across clients. One cycle starts on 21 December 2026.
local addon, ns = ...
local P = { ADDON_NAME=addon, LIMIT=3, LENGTH=150 }
ns.Punch = P

local themes = { "Violet's antics", "Best tank Bezine", "Guild tales" }
local stories = {
    "Violet said the next pull was safe. The tank looked back and counted nine more ogres running up the hill. The monkey quietly put on his boxing gloves.",
    "Bezine is the best tank in the Horde. He pulled half of Blackrock Depths while we were still finding the main door. The other half lined up for a try.",
    "The zeppelin left Orgrimmar without our healer. A kind warlock offered to summon her at the next tower. She was already there selling us tickets home.",
    "Violet promised a shortcut through the Barrens. We followed her for two hours and saw the same kodo twice. On the third lap the kodo joined our guild.",
    "Bezine forgot to bring a shield to Molten Core. He blocked the first swing with a single loaf of bread. The healers asked him to bring more next week.",
    "The guild bank ran out of space again. We found six large bags of apples and a stack of maps to buried treasure. Every map led back to the guild bank.",
    "Violet rolled a one on a shiny new staff. The raid felt really bad and gave her a second chance. Nobody knew you could roll a zero until Violet tried.",
    "The raid asked Bezine to hold the bridge. He held the bridge, the trolls below it and both banks of the river. Even the fish refused to swim past him.",
    "A fresh monkey asked how to earn a Monkey Coin. We sent him to collect ten boar tails in Durotar. He came back with a little pet and nine angry boars.",
    "Violet asked for a portal to Orgrimmar. The mage simply pointed to the gate just behind her. She thanked him for the fastest portal she had ever used.",
    "Bezine tanked a bronze dragon with his back to the wall. The dragon tried to move him with a mighty roar. We are collecting stone to rebuild the wall.",
    "The night began with a quick ready check. One player clicked no and went to make a sandwich. By the time he came back we had opened a roadside tavern.",
    "Violet told the raid to spread out. We gave her the left side of the room and the rest to the boss. She found a hot patch of fire right in the middle.",
    "We asked Bezine how he holds so much threat. He smiled and showed us a very tiny picture of his shield. Even the picture had four wolves attacking it.",
    "Our shaman set down four totems in the middle of camp. The whole raid gathered around the fire for a feast. Nobody remembered to bring the roast meat.",
    "Violet lost a duel outside the bank in town. She demanded a rematch and called for a healer. The training dummy is still waiting for her to come back.",
    "Bezine told the healers to take the night off. He tucked a single bandage in his belt and marched into the cave. We sold that bandage on the way home.",
    "The rogue vanished just before the loot rolled out. We found him in the auction house an hour later. He was selling small maps to his new hiding spot.",
    "Violet said she had packed enough food for the raid. She opened her bags and handed out a single overripe banana. The monkey called for a ready check.",
    "Bezine pulled every ogre in the valley. Our frost mage asked if he could pull a few more for his blizzard. Bezine brought back the entire next valley.",
    "We called for a mount race across the Barrens. The fastest rider took a wrong turn near the Crossroads. A mighty patient turtle won the golden trophy.",
    "Violet wanted to learn how to fish in Ratchet. We told her to cast near a pier and wait for a bite. She cast a fireball and caught a huge pirate ship.",
    "The guild voted for the best tank in Azeroth. Bezine won by a landslide and never left his chair. Even the dungeon bosses sent in their votes for him.",
    "The cook asked for fresh eggs from the nests in the hills. A hunter came back with a big basket full of trouble. The eggs had hatched on the way down.",
    "Violet waved at the guards in Booty Bay. One of them waved back and pointed at her bar tab. The monkey is busy counting out his last two copper coins.",
    "Bezine walked into the arena with one point of health. The crowd went perfectly silent as the gates swung open. The other team asked for a head start.",
    "A mage offered free water to the raid. The monkey asked for a glass with a small umbrella and a straw. The mage opened a portal to the nearest tavern.",
    "Violet told us she could land a perfect jump. We watched her soar over the lava in Blackrock Mountain. Her boots arrived on the far shore without her.",
    "We sent a scout to find the safest route through Dire Maul. He returned with a folded map and one clear instruction. Stand behind Bezine at all times.",
    "We put a skull on one orc and a moon on the other. Our guild mage turned the wrong orc into a sheep. The sheep was the only one who followed the plan.",
    "Violet asked our raid to mark the skull mob. The monkey drew a little one on her map and handed it back. She has been looking for the boss ever since.",
    "The boss tried to knock Bezine off the cliff. We heard a sharp crack and saw a cloud of dust rise from the canyon. The cliff is doing much better now.",
    "The guild went fishing off the coast of Tanaris. We caught a wet boot, two fish and a very angry pirate. The boot won the prize for the biggest catch.",
    "Violet said she was ready to summon. We waited at the summoning stone until we heard a sheep on voice chat. At least we knew a mage had made it there.",
    "Bezine decided to try fishing in the Barrens. He cast his line and pulled the whole oasis at once. Our best tank even holds threat on the sandy shore.",
    "Our druid fell asleep on the road to Mulgore. A passing caravan mistook him for a very large rug. We found him in a canvas tent outside Thunder Bluff.",
    "Violet bet one gold coin she could outrun the zeppelin. We watched her sprint off the tower in Durotar. The spirit healer won by a comfortable margin.",
    "Bezine offered to carry our brand new recruits through the dungeon. We thought he meant one at a time. He came back with all five up on his shoulders.",
    "A warlock promised us a very quick trip to the raid. Two clicks later the entire group was standing in a damp cave. We had summoned the wrong warlock.",
    "Violet found a rare chest deep inside the cave. She cleared the entire room and called us over for the big reveal. Inside was a letter from our rogue.",
    "Our guild blacksmith came to fix the shield Bezine uses. He spent the entire evening looking for a scratch. The best tank also gets the smallest bill.",
    "A fresh monkey asked what to bring to the raid. We told him to pack food and a few potions. He showed up with a master chef and an entire potion shop.",
    "Violet told us to follow the moon to the next raid camp. We reminded her that it was high noon in Mulgore. She asked us all to come back in six hours.",
    "Our healer went to get hot tea during the last pull. Bezine kept the full pack busy until she came back. He even had time to ask for a cup of his own.",
    "Our guild tabard went missing on the road to Ratchet. A merchant claimed he had seen the thief by the docks. A blue parrot was wearing it like a cape.",
    "Violet asked for a little help with her bags. We sent our tailor with three brand new packs. She filled them all with spare bags before the next pull.",
    "Bezine stood between our raiders and a charging wild kodo. Neither one moved for a full minute. The kodo finally turned around and joined the healers.",
    "The raid leader called for silence on the next pull. We heard a crunching sound and a very quiet apology. Someone had given the monkey a bag of chips.",
    "Violet tried to sneak past a sleeping dragon. We heard a loud sneeze and saw a glow of orange. The guild tailor is working on some fireproof eyebrows.",
    "Bezine marked a lone target with a skull. Every mob in the room walked over and lined up behind it. The best tank in the guild runs a very tidy queue.",
    "Our priest asked for a moment to drink. Our tank sat down and the tired rogue put away his daggers. A small army of hungry murlocs agreed to wait too.",
    "Violet called for everyone to use a health potion. The raid obeyed and lived to tell the tale. Violet had a mana potion in her hand and a longer walk.",
    "Our guild rogue tried to steal threat from Bezine. He used every trick in the book and even borrowed a few. The boss never took his eyes off our tank.",
    "The guild held a talent show at the inn in Brill. A hunter taught his wolf to dance around a barrel. The pet won first place and the hunter came last.",
    "Violet said the lift was right behind her. We watched her step off the edge of Thunder Bluff. Halfway down she waved to us from the other wooden lift.",
    "The raid wanted proof that Bezine was the best tank. We sent him into the whelp cave with a little bell. Every whelp followed him home in a neat line.",
    "We took a wrong turn in the depths of Wailing Caverns. Our guide promised the next corner would look familiar. It did for the seventh time that night.",
    "Violet said she had a cunning plan for the final boss. We waited for her to explain it while the door quietly closed. The plan was to let us go first.",
    "Bezine charged into battle with a shield in each hand. We asked him where he put his huge sword. He said the boss could borrow it to make things fair.",
    "Our raid finally found the last piece of the armor set. The whole guild gathered around as the lucky winner put it on. It was a perfect shade of pink.",
    "Violet challenged the monkey to a boxing match. She came prepared with a big shield and a full set of armor. He came prepared with the guild keyboard.",
    "A bronze dragon asked Bezine to go easy on the next pull. The best tank in the Horde agreed to close one eye. The dragon asked him to close the other.",
    "Sonic Death Monkey gathered for a portrait at sunset. We lined up by height and told the taller ones to kneel. The monkey took a picture of his thumb.",
}
P.COUNT = #stories

function P.Deal(day)
    local i = (day - 20808) % P.COUNT
    return stories[i + 1], themes[i % #themes + 1]
end
