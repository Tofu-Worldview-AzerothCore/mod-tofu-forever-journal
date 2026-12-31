/*
 * mod-forever-journal, Tofu Worldview fork: Reputations (PvE: World), server side: every character's standings, and how a faction's is raised. What a standing buys is core's (JournalTofuVendorGoods.cpp, kind F). Addon side: TofuReputations.lua, which has the list of factions.
 *
 *   REP:<req>                      -> REPR:<req>:<rows>, REPD rows, REPE
 *       C,<n>,<guid>,<A Alliance, H Horde>,<class>,<race>,<1 the viewer>,<name>       the account's characters
 *       S,<n>,<faction>*<standing>/...                          a character's standings, -42000 to 42999; one of 0 is not sent
 *       E,<faction>,<stage>                                     the stage a faction opens at, when it is not 0
 *   REPF:<req>:<text>              -> REPFR:<req>:<rows>, REPFD rows, REPFE: <faction>       whose vendors or quests give an item with this in its name
 *   REPI:<req>:<faction>:<creature> -> REPIR:<req>:<rows>:<vendor discount in percent>, REPID rows, REPIE     creature: one that stands at the faction's home, for a faction without a vendor of its own
 *       V,<vendor>,<stage>,<side 0 both, 1 Alliance, 2 Horde>,<zone>,<x x10>,<y x10>,<1 one who sells for many factions>,<place>,<name>,<title>       zone and x, y (percent of its map) of the instance's entrance for one inside; -1 when unknown; then <the stage it is gone at, 0 for never>
 *       H, the same, for the creature asked for
 *       K,<n>,<stage>,<zone, 0 inside an instance>,<instance, 0 for none>,<difficulty, or ->,<place>       a place whose kills raise it
 *       M,<n>,<creature>,<amount>,<last rank a kill counts at>,<instance>,<boss + 1>,<difficulty tab>,<world boss>,<name>       a creature of place n; the four before the name are its page (JournalTofuTargets.h)
 *       Q,<quest>,<amount>,<D daily, W weekly, M monthly, R repeatable>,<stage>,<rank it asks for>,<standing it stops at, - never>,<side>,<name>
 *       N,<count>,<done>,<amount of all>,<amount of those left>       the quests done once
 *       I,<item>,<amount>,<name>       an item that raises it when used
 *       S,<faction>,<percent>,<last rank it counts at>       what it gets of another faction's gains, less than 0 for a rival
 *       R,<item>,<quest>,<rank>,<quality>,<stage>,<side>,<1 a choice>,<item's name>,<quest's name>,<the stage the quest can no longer be begun at, 0 for never>,<the profession of the recipe the item teaches, or 0>,<that recipe's spell>       what quests give that ask for a standing
 *   REPS:<req>:<zone>:<creature>[.<creature>...] -> REPSR:<req>:<rows>, REPSD rows, REPSE: <x x10>,<y x10>       where these creatures stand, in percent of the zone's map, at most 150 places
 *
 * Amounts are what this character gets: the server's rates, the faction's own, and the character's level and race are in them. The viewer's standings come from memory, every other character's from the database.
 *
 * Released under the MIT License.
 */

#include "Creature.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "Journal.h"
#include "JournalAccount.h"
#include "JournalShared.h"
#include "JournalSources.h"
#include "JournalTofu.h"
#include "JournalTofuTargets.h"
#include "JournalTofuSpawnEras.h"
#include "JournalTofuVendorGoods.h"
#include "JournalTofuWorld.h"
#include "MapMgr.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "QuestDef.h"
#include "ReputationMgr.h"
#include "SpellInfo.h"
#include "SpellMgr.h"
#include "StringFormat.h"
#include "Tokenize.h"
#include "World.h"
#include <algorithm>
#include <cmath>
#include <map>
#include <memory>
#include <set>
#include <tuple>
#include <unordered_map>
#include <utility>

namespace
{
    using namespace Journal;
    using Vendors::Spot;

    constexpr uint8 FOR_GOOD = 255;           // the end of what never goes away
    constexpr std::size_t MANY_FACTIONS = 4;  // a vendor for this many or more is no faction's own: the tabard and ammunition sellers
    constexpr std::size_t MAX_SPOTS = 150;    // of the creatures asked for, in one zone
    constexpr std::size_t MAX_CREATURES = 40; // of one request
    constexpr std::size_t PAIRS_PER_ROW = 12;

    std::vector<FactionEntry const*> const& Factions()
    {
        static std::vector<FactionEntry const*> const factions = []()
        {
            std::vector<FactionEntry const*> out;
            for (FactionEntry const* f : sFactionStore)
                if (f && f->CanHaveReputation())
                    out.push_back(f);
            return out;
        }();
        return factions;
    }

    // ReputationMgr::GetBaseReputation, for a character that isn't in the world.
    int32 BaseOf(FactionEntry const* f, uint8 race, uint8 cls)
    {
        uint32 const raceBit = race ? 1u << (race - 1) : 0, classBit = cls ? 1u << (cls - 1) : 0;
        for (int i = 0; i < 4; ++i)
            if (((f->BaseRepRaceMask[i] & raceBit) || (!f->BaseRepRaceMask[i] && f->BaseRepClassMask[i])) && ((f->BaseRepClassMask[i] & classBit) || !f->BaseRepClassMask[i]))
                return f->BaseRepValue[i];
        return 0;
    }

    // The stage a faction opens at: its raid's or its island's, else its expansion's by the heading it has in the game's own list.
    uint8 StageOf(FactionEntry const* f)
    {
        constexpr std::pair<uint32, uint32> RAIDS[] = { { 270, 309 }, { 910, 531 }, { 967, 532 }, { 990, 534 }, { 1012, 564 }, { 1156, 631 } }; // Zandalar Tribe, Brood of Nozdormu, The Violet Eye, The Scale of the Sands, Ashtongue Deathsworn, The Ashen Verdict
        constexpr uint32 SHATTERED_SUN = 1077, QUEL_DANAS = 4080, HELLFIRE = 3483, BOREAN_TUNDRA = 3537;
        for (auto const& [faction, map] : RAIDS)
            if (faction == f->ID)
                return Index::MapEra(map);
        if (f->ID == SHATTERED_SUN)
            return Era::Zone(530, QUEL_DANAS);
        switch (f->team)
        {
            case 936: case 980: return Era::Zone(530, HELLFIRE);                                        // Shattrath City, The Burning Crusade
            case 1037: case 1052: case 1097: case 1117: return Era::Zone(571, BOREAN_TUNDRA);           // Alliance Vanguard, Horde Expedition, Wrath of the Lich King, Sholazar Basin
            default: return 0;
        }
    }

    void AddStandings(std::vector<std::string>& rows, std::size_t index, std::map<uint32, int32> const& standings)
    {
        std::string row;
        std::size_t pairs = 0;
        auto flush = [&]()
        {
            if (pairs)
                rows.push_back("S," + std::to_string(index) + "," + row);
            row.clear();
            pairs = 0;
        };
        for (auto const& [faction, standing] : standings)
        {
            if (!standing)
                continue;
            row += (pairs ? "/" : "") + std::to_string(faction) + "*" + std::to_string(standing);
            if (++pairs == PAIRS_PER_ROW)
                flush();
        }
        flush();
    }

    void HandleStandings(Player* player, std::string const& req)
    {
        Account::Load(player, {}, [req](Player* viewer, Account::Snapshot const& snap)
        {
            if (!viewer)
                return;
            auto rows = std::make_shared<std::vector<std::string>>();
            for (FactionEntry const* f : Factions())
                if (uint8 const stage = StageOf(f))
                    rows->push_back(Acore::StringFormat("E,{},{}", f->ID, uint32(stage)));
            auto characters = std::make_shared<std::vector<Account::Character>>(snap.characters);
            std::string others;
            for (std::size_t i = 0; i < characters->size(); ++i)
            {
                Account::Character const& c = (*characters)[i];
                bool const own = c.guid == snap.viewer;
                rows->push_back(Acore::StringFormat("C,{},{},{},{},{},{},{}", i, c.guid, c.team == TEAM_HORDE ? 'H' : 'A', uint32(c.cls), uint32(c.race), own ? 1 : 0, Escape(c.name, 24)));
                if (!own)
                    others += (others.empty() ? "" : ",") + std::to_string(c.guid);
            }
            // The callback runs on this session too, so the session outlives it; the character may have changed.
            WorldSession* session = viewer->GetSession();
            uint32 const guid = snap.viewer;
            auto answer = [session, guid, req, rows, characters](QueryResult result)
            {
                Player* asker = session->GetPlayer();
                if (!asker || asker->GetGUID().GetCounter() != guid)
                    return;
                std::unordered_map<uint32, std::unordered_map<uint32, int32>> gained;
                if (result)
                    do
                    {
                        Field* f = result->Fetch();
                        gained[uint32(f[0].Get<uint64>())][uint32(f[1].Get<uint64>())] = int32(f[2].Get<int64>());
                    } while (result->NextRow());
                for (std::size_t i = 0; i < characters->size(); ++i)
                {
                    Account::Character const& c = (*characters)[i];
                    std::map<uint32, int32> standings;
                    for (FactionEntry const* f : Factions())
                    {
                        if (c.guid == guid)
                            standings[f->ID] = asker->GetReputationMgr().GetReputation(f);
                        else
                        {
                            auto const& own = gained[c.guid];
                            auto const itr = own.find(f->ID);
                            standings[f->ID] = BaseOf(f, c.race, c.cls) + (itr == own.end() ? 0 : itr->second);
                        }
                    }
                    AddStandings(*rows, i, standings);
                }
                Send(asker, "REPR:" + req + ":" + std::to_string(rows->size()));
                SendRows(asker, "REPD:" + req, *rows);
                Send(asker, "REPE:" + req);
            };
            if (others.empty())
                answer(nullptr);
            else
                session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(Acore::StringFormat("SELECT CAST(`guid` AS UNSIGNED), CAST(`faction` AS UNSIGNED), CAST(`standing` AS SIGNED) FROM `character_reputation` WHERE `guid` IN ({}) AND `standing` <> 0", others)).WithCallback(answer));
        });
    }

    // ---- what raises a faction: read once, as it changes only with the database -----------------

    // A row of creature_onkill_reputation for one of its two factions.
    struct Kill { uint32 entry = 0; std::string difficulty; float value = 0.0f; uint8 until = 0; uint8 level = 0; uint8 side = 0; }; // side: 1 Alliance, 2 Horde alone, 0 both

    std::map<uint32, std::vector<Kill>> const& Kills()
    {
        static std::map<uint32, std::vector<Kill>> const kills = []()
        {
            // a difficulty's own creature: the one that is spawned, and which difficulty
            std::unordered_map<uint32, std::pair<uint32, uint8>> baseOf;
            for (auto const& [entry, t] : *sObjectMgr->GetCreatureTemplates())
                for (uint8 i = 0; i < MAX_DIFFICULTY - 1; ++i)
                    if (t.DifficultyEntry[i])
                        baseOf[t.DifficultyEntry[i]] = { entry, uint8(i + 1) };
            std::map<uint32, std::vector<Kill>> out;
            for (auto const& [entry, t] : *sObjectMgr->GetCreatureTemplates())
            {
                ReputationOnKillEntry const* rep = sObjectMgr->GetReputationOnKilEntry(entry);
                if (!rep)
                    continue;
                auto const base = baseOf.find(entry);
                uint32 const spawned = base == baseOf.end() ? entry : base->second.first;
                std::string difficulty;
                if (base != baseOf.end())
                {
                    std::vector<Spot> at = Vendors::SomeSpotsOf(spawned, 1);
                    if (at.empty())
                        at = Vendors::HomesOf(spawned);
                    MapEntry const* map = at.empty() ? nullptr : sMapStore.LookupEntry(at.front().map);
                    if (map && map->IsRaid())
                        difficulty = base->second.second == RAID_DIFFICULTY_25MAN_NORMAL ? "25 Player" : base->second.second == RAID_DIFFICULTY_10MAN_HEROIC ? "10 Player (Heroic)" : "25 Player (Heroic)";
                    else
                        difficulty = "Heroic";
                }
                // Player::RewardReputation: of a row that depends on the team, the first is the Alliance's and the second the Horde's.
                for (auto const& [faction, value, until, side] : { std::tuple{ rep->RepFaction1, rep->RepValue1, rep->ReputationMaxCap1, uint8(1) }, std::tuple{ rep->RepFaction2, rep->RepValue2, rep->ReputationMaxCap2, uint8(2) } })
                    if (faction && value > 0.0f)
                        out[faction].push_back({ spawned, difficulty, value, uint8(until), uint8(t.maxlevel), rep->TeamDependent ? side : uint8(0) });
            }
            return out;
        }();
        return kills;
    }

    struct KillPlace
    {
        uint32 map = 0;
        uint32 zone = 0;
        std::string difficulty;
        bool operator<(KillPlace const& o) const { return std::tie(map, zone, difficulty) < std::tie(o.map, o.zone, o.difficulty); }
    };
    using KillPlaces = std::map<KillPlace, std::map<uint32, Kill const*>>; // by creature

    KillPlaces const& KillPlacesOf(uint32 faction)
    {
        static std::map<uint32, KillPlaces> known;
        auto const [itr, added] = known.try_emplace(faction);
        auto const kills = added ? Kills().find(faction) : Kills().end();
        if (kills != Kills().end())
            for (Kill const& k : kills->second)
                for (Spot const& s : Vendors::HomesOf(k.entry))
                    itr->second[{ s.map, s.zone, k.difficulty }].emplace(k.entry, &k);
        return itr->second;
    }

    struct QuestGain { Quest const* quest = nullptr; float value = 0.0f; };

    // What Player::RewardReputation gives for a quest before the character's own part in it.
    float QuestValue(Quest const* quest, uint32 i)
    {
        if (quest->RewardFactionValueIdOverride[i])
            return quest->RewardFactionValueIdOverride[i] / 100.0f;
        QuestFactionRewEntry const* row = sQuestFactionRewardStore.LookupEntry(quest->RewardFactionValueId[i] < 0 ? 2 : 1);
        return row ? float(row->QuestRewFactionValue[std::abs(quest->RewardFactionValueId[i])]) : 0.0f;
    }

    std::map<uint32, std::vector<QuestGain>> const& QuestGains()
    {
        static std::map<uint32, std::vector<QuestGain>> const gains = []()
        {
            std::map<uint32, std::vector<QuestGain>> out;
            for (auto const& [id, quest] : sObjectMgr->GetQuestTemplates())
                for (uint32 i = 0; i < QUEST_REPUTATIONS_COUNT; ++i)
                    if (quest->RewardFactionId[i])
                        if (float const value = QuestValue(quest, i); value > 0.0f)
                            out[quest->RewardFactionId[i]].push_back({ quest, value });
            return out;
        }();
        return gains;
    }

    struct QuestReward { uint32 item = 0; Quest const* quest = nullptr; uint8 rank = 0; bool choice = false; };

    // The items of quests that ask for more than a stranger's standing: to be taken, or to be turned in, as the sets of Ahn'Qiraj and Zul'Gurub do.
    std::map<uint32, std::vector<QuestReward>> const& QuestRewards()
    {
        static std::map<uint32, std::vector<QuestReward>> const rewards = []()
        {
            std::map<uint32, std::vector<QuestReward>> out;
            for (auto const& [id, quest] : sObjectMgr->GetQuestTemplates())
            {
                std::map<uint32, int32> asked;
                for (auto const& [faction, value] : { std::pair{ quest->GetRequiredMinRepFaction(), quest->GetRequiredMinRepValue() }, std::pair{ quest->GetRepObjectiveFaction(), quest->GetRepObjectiveValue() } })
                    if (faction && value > 0)
                        asked[faction] = std::max(asked[faction], value);
                for (auto const& [faction, value] : asked)
                {
                    std::vector<QuestReward>& list = out[faction];
                    uint8 const rank = uint8(ReputationMgr::ReputationToRank(value));
                    for (uint32 i = 0; i < QUEST_REWARDS_COUNT; ++i)
                        if (quest->RewardItemId[i])
                            list.push_back({ quest->RewardItemId[i], quest, rank, false });
                    for (uint32 i = 0; i < QUEST_REWARD_CHOICES_COUNT; ++i)
                        if (quest->RewardChoiceItemId[i])
                            list.push_back({ quest->RewardChoiceItemId[i], quest, rank, true });
                }
            }
            return out;
        }();
        return rewards;
    }

    // The items that give a standing when they are used: commendations, insignia, and the like.
    std::map<uint32, std::map<uint32, int32>> const& ItemGains()
    {
        static std::map<uint32, std::map<uint32, int32>> const gains = []()
        {
            std::map<uint32, std::map<uint32, int32>> out;
            for (auto const& [entry, proto] : *sObjectMgr->GetItemTemplateStore())
                for (auto const& spell : proto.Spells)
                    if (SpellInfo const* info = spell.SpellId > 0 ? sSpellMgr->GetSpellInfo(uint32(spell.SpellId)) : nullptr)
                        for (SpellEffectInfo const& effect : info->Effects)
                            if (effect.Effect == SPELL_EFFECT_REPUTATION && effect.CalcValue() > 0 && !Shared::IsMarked(proto.Name1, { "deprecated", "[ph]", "unused" }, { "test", "old", "monster" }))
                                out[uint32(effect.MiscValue)][entry] = effect.CalcValue();
            return out;
        }();
        return gains;
    }

    // ---- one faction ----------------------------------------------------------------------------

    struct Pin { uint32 zone = 0; int32 x = -1; int32 y = -1; };

    // Where a spot is on a zone's map; inside an instance, where its entrance is.
    Pin PinOf(Spot const& s)
    {
        // Instances under a mountain two zones share, whose own area has no map.
        constexpr std::pair<uint32, uint32> ENTRANCES[] = { { 230, 51 } }; // Blackrock Depths: Searing Gorge
        static std::map<uint32, std::tuple<uint32, float, float>> entrances;
        Pin pin;
        float x = s.x, y = s.y;
        pin.zone = s.zone;
        if (!s.zone)
        {
            auto const [itr, added] = entrances.try_emplace(s.map, 0u, 0.0f, 0.0f);
            if (added)
            {
                MapEntry const* map = sMapStore.LookupEntry(s.map);
                int32 outside = 0;
                float outX = 0.0f, outY = 0.0f;
                if (map && map->GetEntrancePos(outside, outX, outY) && (outX != 0.0f || outY != 0.0f))
                {
                    uint32 zone = 0;
                    for (auto const& [inside, known] : ENTRANCES)
                        if (inside == s.map)
                            zone = known;
                    itr->second = { zone ? zone : Shared::TopZone(sMapMgr->GetZoneId(PHASEMASK_NORMAL, uint32(outside), outX, outY, 0.0f)), outX, outY };
                }
            }
            std::tie(pin.zone, x, y) = itr->second;
        }
        if (!pin.zone)
            return pin;
        Map2ZoneCoordinates(x, y, pin.zone);
        if (x >= 0.0f && x <= 100.0f && y >= 0.0f && y <= 100.0f)
        {
            pin.x = int32(std::lround(x * 10.0f));
            pin.y = int32(std::lround(y * 10.0f));
        }
        return pin;
    }

    std::string SpotRow(char kind, Spot const& s, Vendors::Stages const& stages, bool many)
    {
        CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(s.entry);
        Pin const pin = PinOf(s);
        return Acore::StringFormat("{},{},{},{},{},{},{},{},{},{},{},{}", kind, s.entry, uint32(stages.from), uint32(Vendors::SideOf(s.entry)), pin.zone, pin.x, pin.y, many ? 1 : 0, Escape(Vendors::PlaceName(s), 40), Escape(t ? t->Name : "", 40), Escape(t ? t->SubName : "", 40), stages.until == FOR_GOOD ? 0u : uint32(stages.until));
    }

    void AddVendors(std::vector<std::string>& rows, Player* player, uint32 faction)
    {
        static std::set<uint32> const many = []()
        {
            std::map<uint32, std::size_t> count;
            for (auto const& [f, goods] : Vendors::GoodsByFaction())
                for (uint32 vendor : goods.vendors)
                    ++count[vendor];
            std::set<uint32> out;
            for (auto const& [vendor, factions] : count)
                if (factions >= MANY_FACTIONS)
                    out.insert(vendor);
            return out;
        }();
        auto const goods = Vendors::GoodsByFaction().find(faction);
        if (goods == Vendors::GoodsByFaction().end())
            return;
        std::set<std::tuple<std::string, std::string, std::string>> listed;
        for (uint32 vendor : goods->second.vendors)
            for (Spot const& s : Vendors::HomesOf(vendor))
                if (std::optional<Vendors::Stages> const stages = Vendors::StagesAt(player, s, true))
                {
                    CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(vendor);
                    if (t && listed.emplace(Vendors::PlaceName(s), t->Name, t->SubName).second)
                        rows.push_back(SpotRow('V', s, *stages, many.count(vendor) > 0));
                }
    }

    int32 Gain(Player* player, ReputationSource source, uint32 level, float value, uint32 faction)
    {
        return int32(std::lround(player->CalculateReputationGain(source, level, value, int32(faction)) * sWorld->getRate(RATE_REPUTATION_GAIN)));
    }

    uint8 StageAt(uint32 map, uint32 zone)
    {
        Index::Place place;
        return Shared::IsOpenMapOrEnclave(map) ? Era::Zone(map, zone) : Index::FindInstanceOnMap(map, place) ? place.reqState : Index::MapEra(map);
    }

    void AddKills(std::vector<std::string>& rows, Player* player, uint32 faction)
    {
        std::size_t index = 0;
        uint8 const other = player->GetTeamId(true) == TEAM_HORDE ? 1 : 2;
        for (auto const& [place, creatures] : KillPlacesOf(faction))
        {
            Index::Place inside;
            uint32 const instance = !place.zone && Index::FindInstanceOnMap(place.map, inside) ? inside.instance : 0;
            std::vector<std::string> found;
            for (auto const& [entry, k] : creatures)
            {
                CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
                int32 const amount = t && k->side != other ? Gain(player, REPUTATION_SOURCE_KILL, k->level, k->value, faction) : 0;
                if (amount <= 0)
                    continue;
                Journal::Targets::Page page = Journal::Targets::OfCreature(entry);
                if (!page)
                    page.instance = instance;
                found.push_back(Acore::StringFormat("M,{},{},{},{},{},{}", index, entry, amount, uint32(k->until), Journal::Targets::Fields(page), Escape(t->Name, 60)));
            }
            if (found.empty())
                continue;
            rows.push_back(Acore::StringFormat("K,{},{},{},{},{},{}", index, uint32(StageAt(place.map, place.zone)), place.zone, instance, Escape(place.difficulty, 24), Escape(place.zone ? Index::AreaName(place.zone) : Index::MapName(place.map), 40)));
            rows.insert(rows.end(), found.begin(), found.end());
            ++index;
        }
    }

    ReputationSource SourceOf(Quest const* quest)
    {
        return quest->IsDaily() ? REPUTATION_SOURCE_DAILY_QUEST : quest->IsWeekly() ? REPUTATION_SOURCE_WEEKLY_QUEST : quest->IsMonthly() ? REPUTATION_SOURCE_MONTHLY_QUEST : quest->IsRepeatable() ? REPUTATION_SOURCE_REPEATABLE_QUEST : REPUTATION_SOURCE_QUEST;
    }

    // Where Quests lists a quest the character can see: its stage and its side; none for the others.
    std::optional<std::pair<uint8, uint8>> Listed(Player* player, Quest const* quest)
    {
        uint32 zone = 0;
        int8 team = -1;
        if (!Quests::PlaceOf(quest->GetQuestId(), zone, team) || !Quests::Visible(player, quest))
            return std::nullopt;
        AreaTableEntry const* area = zone ? sAreaTableStore.LookupEntry(zone) : nullptr;
        return std::pair{ area ? Era::Zone(area->mapid, zone) : uint8(0), uint8(team == TEAM_ALLIANCE ? 1 : team == TEAM_HORDE ? 2 : 0) };
    }

    void AddQuests(std::vector<std::string>& rows, Player* player, uint32 faction)
    {
        auto const gains = QuestGains().find(faction);
        if (gains == QuestGains().end())
            return;
        uint32 count = 0, done = 0;
        int32 all = 0, left = 0;
        for (auto const& [quest, value] : gains->second)
        {
            auto const place = Listed(player, quest);
            if (!place)
                continue;
            ReputationSource const source = SourceOf(quest);
            int32 const amount = Gain(player, source, uint32(player->GetQuestLevel(quest)), value, faction);
            if (amount <= 0)
                continue;
            if (source == REPUTATION_SOURCE_QUEST)
            {
                bool const over = player->GetQuestRewardStatus(quest->GetQuestId());
                ++count;
                done += over ? 1 : 0;
                all += amount;
                left += over ? 0 : amount;
                continue;
            }
            uint32 const from = quest->GetRequiredMinRepFaction() == faction ? uint32(ReputationMgr::ReputationToRank(quest->GetRequiredMinRepValue())) : 0;
            // Player::SatisfyQuestReputation refuses it from this standing on.
            std::optional<int32> until;
            if (quest->GetRequiredMaxRepFaction() == faction)
                until = quest->GetRequiredMaxRepValue();
            if (quest->GetRepObjectiveFaction2() == faction)
                until = std::min(until.value_or(quest->GetRepObjectiveValue2()), quest->GetRepObjectiveValue2());
            char const repeat = quest->IsDaily() ? 'D' : quest->IsWeekly() ? 'W' : quest->IsMonthly() ? 'M' : 'R';
            rows.push_back(Acore::StringFormat("Q,{},{},{},{},{},{},{},{}", quest->GetQuestId(), amount, repeat, uint32(place->first), from, until ? std::to_string(*until) : "-", uint32(place->second), Escape(quest->GetTitle(), 80)));
        }
        if (count)
            rows.push_back(Acore::StringFormat("N,{},{},{},{}", count, done, all, left));
    }

    void AddItems(std::vector<std::string>& rows, Player* player, uint32 faction)
    {
        if (auto const items = ItemGains().find(faction); items != ItemGains().end())
            for (auto const& [item, value] : items->second)
                if (ItemTemplate const* proto = sObjectMgr->GetItemTemplate(item))
                    rows.push_back(Acore::StringFormat("I,{},{},{}", item, Gain(player, REPUTATION_SOURCE_SPELL, 0, float(value), faction), Escape(proto->Name1, 60)));
    }

    void AddSpillover(std::vector<std::string>& rows, uint32 faction)
    {
        for (FactionEntry const* f : Factions())
            if (RepSpilloverTemplate const* spill = sObjectMgr->GetRepSpilloverTemplate(f->ID))
                for (uint32 i = 0; i < MAX_SPILLOVER_FACTIONS; ++i)
                    if (spill->faction[i] == faction && spill->faction_rate[i] != 0.0f)
                        rows.push_back(Acore::StringFormat("S,{},{},{}", f->ID, int32(std::lround(spill->faction_rate[i] * 100.0f)), spill->faction_rank[i]));
    }

    void AddRewards(std::vector<std::string>& rows, Player* player, uint32 faction)
    {
        auto const rewards = QuestRewards().find(faction);
        if (rewards == QuestRewards().end())
            return;
        for (QuestReward const& r : rewards->second)
        {
            ItemTemplate const* proto = sObjectMgr->GetItemTemplate(r.item);
            auto const place = proto ? Listed(player, r.quest) : std::nullopt;
            if (!place)
                continue;
            auto const [skill, spell] = Vendors::RecipeOf(*proto);
            rows.push_back(Acore::StringFormat("R,{},{},{},{},{},{},{},{},{},{},{},{}", r.item, r.quest->GetQuestId(), uint32(r.rank), uint32(proto->Quality), uint32(place->first), uint32(place->second), r.choice ? 1 : 0, Escape(proto->Name1, 60), Escape(r.quest->GetTitle(), 60), uint32(Quests::EndOf(r.quest->GetQuestId())), skill, spell));
        }
    }

    // How much less the faction's vendors ask of the character, in percent.
    int32 DiscountOf(Player* player, uint32 faction)
    {
        for (FactionTemplateEntry const* t : sFactionTemplateStore)
            if (t && t->faction == faction)
                return int32(std::lround((1.0f - player->GetReputationPriceDiscount(t)) * 100.0f));
        return 0;
    }

    void HandleFaction(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 id = 0, home = 0;
        FactionEntry const* faction = args.size() > 2 && ParseUInt(args[2], id) ? sFactionStore.LookupEntry(id) : nullptr;
        if (!faction || !faction->CanHaveReputation())
        {
            SendError(player, req, "faction");
            return;
        }
        std::vector<std::string> rows;
        AddVendors(rows, player, id);
        if (args.size() > 3 && ParseUInt(args[3], home) && home)
            if (std::vector<Spot> const spots = Vendors::SomeSpotsOf(home, 1); !spots.empty())
                rows.push_back(SpotRow('H', spots.front(), { StageAt(spots.front().map, spots.front().zone), FOR_GOOD }, false));
        AddKills(rows, player, id);
        AddQuests(rows, player, id);
        AddItems(rows, player, id);
        AddSpillover(rows, id);
        AddRewards(rows, player, id);
        Send(player, Acore::StringFormat("REPIR:{}:{}:{}", req, rows.size(), DiscountOf(player, id)));
        SendRows(player, "REPID:" + req, rows);
        Send(player, "REPIE:" + req);
    }

    // ---- where creatures stand ------------------------------------------------------------------

    void HandleSpots(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 zone = 0;
        if (args.size() < 4 || !ParseUInt(args[2], zone) || !zone)
        {
            SendError(player, req, "zone");
            return;
        }
        std::set<std::pair<long, long>> spots;
        std::size_t asked = 0;
        for (std::string_view text : Acore::Tokenize(args[3], '.', false))
        {
            uint32 entry = 0;
            if (++asked > MAX_CREATURES)
                break;
            if (!ParseUInt(text, entry))
                continue;
            for (Spot const& s : Vendors::HomesOf(entry))
            {
                float x = 0.0f, y = 0.0f;
                if (s.zone == zone && spots.size() < MAX_SPOTS && Shared::ZonePercent(zone, s.x, s.y, x, y) && x >= 0.0f && x <= 100.0f && y >= 0.0f && y <= 100.0f)
                    spots.emplace(std::lround(x * 10.0f), std::lround(y * 10.0f));
            }
        }
        std::vector<std::string> rows;
        for (auto const& [x, y] : spots)
            rows.push_back(Acore::StringFormat("{},{}", x, y));
        Send(player, "REPSR:" + req + ":" + std::to_string(rows.size()));
        SendRows(player, "REPSD:" + req, rows);
        Send(player, "REPSE:" + req);
    }

    // ---- the search -----------------------------------------------------------------------------

    void HandleSearch(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        static std::vector<std::pair<uint32, std::string>> const names = []()
        {
            std::set<std::pair<uint32, uint32>> items;
            for (auto const& [faction, goods] : Vendors::GoodsByFaction())
                for (uint32 item : goods.items)
                    items.emplace(faction, item);
            for (auto const& [faction, rewards] : QuestRewards())
                for (QuestReward const& r : rewards)
                    items.emplace(faction, r.item);
            std::vector<std::pair<uint32, std::string>> out;
            for (auto const& [faction, item] : items)
                if (ItemTemplate const* proto = sObjectMgr->GetItemTemplate(item))
                    out.emplace_back(faction, Lower(proto->Name1));
            return out;
        }();
        std::string const text = Lower(args.size() > 2 ? args[2] : std::string_view());
        std::set<uint32> found;
        if (text.size() > 1)
            for (auto const& [faction, name] : names)
                if (name.find(text) != std::string::npos)
                    found.insert(faction);
        std::vector<std::string> rows;
        for (uint32 faction : found)
            rows.push_back(std::to_string(faction));
        Send(player, "REPFR:" + req + ":" + std::to_string(rows.size()));
        SendRows(player, "REPFD:" + req, rows);
        Send(player, "REPFE:" + req);
    }

    void Handle(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        if (command == "REP")
            HandleStandings(player, req);
        else if (command == "REPI")
            HandleFaction(player, req, args);
        else if (command == "REPS")
            HandleSpots(player, req, args);
        else if (command == "REPF")
            HandleSearch(player, req, args);
        else
            SendError(player, req, "unknown");
    }
}

void AddJournalTofuReputations()
{
    Journal::RegisterCommand("REP", Handle, 2.0f);
}
