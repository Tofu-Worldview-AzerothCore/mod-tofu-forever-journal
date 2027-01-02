/*
 * mod-forever-journal, Tofu Worldview fork: the Statistics sub-tab of Accomplishments (claude/cj/achievements.md), server side. Addon side: addon/Journal/TofuStatistics.lua.
 *
 * The client gives this character's own values (GetStatistic). What it cannot know is the rest of the account:
 *
 *   STAT:<req>  -> STATR:<req>:<rows>, STATD rows, STATE   every statistic with a value on some character of the account
 *       row  <id>,<kind>,<Alliance>,<Horde>,<account>,<character>
 *            kind  N a number, G copper, M the criterion that leads (its id; the client has its name), 0 when nothing counted, S a number the client can't put together itself: its row is always sent, and the character's value is the server's too
 *
 * The Journal's own records, which the game has no statistic of, for the asking character, each faction's characters, and the account. A row is sent at 0 too, so that the page can list it:
 *
 *   STATJ:<req> -> STATJR:<req>:<rows>, STATJD rows, STATJE
 *       row  <key><id>,<character>,<Alliance>,<Horde>,<account>[,<name>]
 *            O<objective>  times a world PvP objective was captured (its gameobject entry), Silithyst turned in (O4162, both factions' camps), or the Gurubashi Arena chest looted; name: the objective's
 *            K<tier>, X<tier>  bounty targets killed, and deaths to them: 0 all of them, 1 gankers, 2 assassins, 3 elites
 *            R<size>  best arena team rank with a team of that size (the lowest; 0 for none)
 *            C<n>  collected, each thing once however many characters have it: 1 mounts, 2 companion pets, 3 toys in trophy slots, 4 recipes, 5 lore entries, 6 books
 *            M<n>  copper at Booty Bay: 1 lost to Asmongold, 2 repaid to Blackwater Lending
 *
 * A bounty target that left its guild keeps the tier the Journal recorded at a kill of it (KIND_BOUNTY_TARGET); one never killed then counts only in 0.
 *
 * The statistics the core never counts (largest hit and heal dealt and received, total damage and healing received) and damage and healing done outside battlegrounds are recorded here too, through the OnDamage and OnHeal script hooks, from the day this was built.
 *
 * The Journal's PvP counts (killing blows, honor earned, and the rest) are PVPG's (JournalTofuPvpFigures.cpp); the page asks for both.
 *
 * Both hearthstones and both Hoggers add up (TwoAssets). A statistic is a counter achievement; its value comes from its criteria's counters (character_achievement_progress), put together as Achievement.dbc's flags say: SUMM adds the criteria, MAX_USED names the one with the most, REQ_COUNT counts the finished ones, and otherwise there is one that matters. How counters of several characters go together: JournalTofuCounters.h. Averages per day (AVERAGE) have no account value and are left out.
 *
 * Released under the MIT License.
 */

#include "Journal.h"
#include "JournalAccount.h"
#include "JournalTofu.h"
#include "JournalTofuGoals.h"
#include "JournalTofuCounters.h"
#include "AchievementMgr.h"
#include "Battleground.h"
#include "Config.h"
#include "Creature.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "Guild.h"
#include "GuildMgr.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "ScriptMgr.h"
#include "SpellInfo.h"
#include "SpellMgr.h"
#include "StringFormat.h"
#include "WorldSession.h"
#include <algorithm>
#include <array>
#include <map>
#include <memory>
#include <set>
#include <vector>

#if __has_include("TofuAutonomousAlt.h")
#include "TofuAutonomousAlt.h"
#define TOFU_STAT_HAS_GANKERS 1
#endif

#if __has_include("TofuPopulation.h")
#include "TofuPopulation.h"
#define TOFU_STAT_HAS_ELITES 1
#endif

namespace Journal::Collections
{
    bool TofuIsToy(uint32 item); // JournalCollections.cpp
}

namespace
{
    using namespace Journal;

    bool IsStatistic(AchievementEntry const* ach)
    {
        return ach && (ach->flags & ACHIEVEMENT_FLAG_COUNTER) && !(ach->flags & (ACHIEVEMENT_FLAG_HIDDEN | ACHIEVEMENT_FLAG_AVERAGE));
    }

    // Statistics with one criterion per spell or creature that together are the count: both hearthstone spells, both Hoggers.
    bool TwoAssets(AchievementEntry const* ach, AchievementCriteriaEntryList const& criteria)
    {
        if ((ach->flags & (ACHIEVEMENT_FLAG_SUMM | ACHIEVEMENT_FLAG_MAX_USED | ACHIEVEMENT_FLAG_REQ_COUNT)) || criteria.size() < 2)
            return false;
        uint32 const type = criteria.front()->requiredType;
        if (type != ACHIEVEMENT_CRITERIA_TYPE_CAST_SPELL && type != ACHIEVEMENT_CRITERIA_TYPE_KILLED_BY_CREATURE)
            return false;
        std::set<uint32> assets;
        for (AchievementCriteriaEntry const* c : criteria)
            if (c->requiredType != type || !assets.insert(c->raw.field3).second)
                return false;
        return true;
    }

    // First Aid skill carries a stray Alchemy criterion that asks for 0 points: a skill statistic leaves such a criterion out when another asks for points.
    bool Stray(AchievementCriteriaEntry const* c, AchievementCriteriaEntryList const& criteria)
    {
        return c->requiredType == ACHIEVEMENT_CRITERIA_TYPE_REACH_SKILL_LEVEL && !c->raw.count
            && std::any_of(criteria.begin(), criteria.end(), [](AchievementCriteriaEntry const* o) { return o->raw.count != 0; });
    }

    // The value of one side; for MAX_USED the id of the leading criterion.
    uint64 StatisticValue(Counters::Table const& counters, AchievementEntry const* ach, AchievementCriteriaEntryList const& criteria, Counters::Side side)
    {
        uint64 out = 0;
        uint64 lead = 0;
        bool const add = TwoAssets(ach, criteria);
        for (AchievementCriteriaEntry const* c : criteria)
        {
            if (Stray(c, criteria))
                continue;
            uint64 const value = counters.Value(c, side);
            if (ach->flags & ACHIEVEMENT_FLAG_MAX_USED)
            {
                if (value > lead)
                {
                    lead = value;
                    out = c->ID;
                }
            }
            else if (ach->flags & ACHIEVEMENT_FLAG_REQ_COUNT)
                out += value >= std::max<uint32>(1, c->raw.count) ? 1 : 0;
            else if (add || (ach->flags & ACHIEVEMENT_FLAG_SUMM))
                out += value;
            else
                out = std::max(out, value);
        }
        return out;
    }

    template <typename Fn>
    void ForEachStatistic(Fn fn)
    {
        for (uint32 id = 0; id < sAchievementStore.GetNumRows(); ++id)
        {
            AchievementEntry const* ach = sAchievementStore.LookupEntry(id);
            if (!IsStatistic(ach))
                continue;
            if (AchievementCriteriaEntryList const* criteria = sAchievementMgr->GetAchievementCriteriaByAchievement(ach->refAchievement ? ach->refAchievement : ach->ID))
                fn(ach, *criteria);
        }
    }

    void SendStatistics(Player* player, std::string const& req, Counters::Table const& counters)
    {
        std::vector<std::string> rows;
        ForEachStatistic([&](AchievementEntry const* ach, AchievementCriteriaEntryList const& criteria)
        {
            uint64 const all = StatisticValue(counters, ach, criteria, Counters::SIDE_ALL);
            bool const ours = TwoAssets(ach, criteria) || std::any_of(criteria.begin(), criteria.end(), [&](AchievementCriteriaEntry const* c) { return Stray(c, criteria); });
            if (!all && !ours)
                return;
            bool const money = std::any_of(criteria.begin(), criteria.end(), [](AchievementCriteriaEntry const* c) { return (c->flags & ACHIEVEMENT_CRITERIA_FLAG_MONEY_COUNTER) != 0; });
            char const kind = ours ? 'S' : (ach->flags & ACHIEVEMENT_FLAG_MAX_USED) ? 'M' : money ? 'G' : 'N';
            rows.push_back(Acore::StringFormat("{},{},{},{},{},{}", ach->ID, kind, StatisticValue(counters, ach, criteria, Counters::SIDE_ALLIANCE), StatisticValue(counters, ach, criteria, Counters::SIDE_HORDE), all, StatisticValue(counters, ach, criteria, Counters::SIDE_OWN)));
        });
        Send(player, "STATR:" + req + ":" + std::to_string(rows.size()));
        SendRows(player, "STATD:" + req, rows);
        Send(player, "STATE:" + req);
    }

    // ---- the Journal's own records ----

    // One figure in each column, in the order the row sends them.
    enum Column : uint8 { COL_CHARACTER = 0, COL_ALLIANCE, COL_HORDE, COL_ACCOUNT, COL_COUNT };
    using Figure = std::array<uint64, COL_COUNT>;
    constexpr Account::View VIEWS[COL_COUNT] = { Account::View::CHARACTER, Account::View::ALLIANCE, Account::View::HORDE, Account::View::ACCOUNT };

    // The world PvP objectives (OBJECTIVES in JournalTofuPvpProgress.cpp). Silithyst has a turn-in area trigger per faction; both are one figure here, under the Alliance's.
    constexpr uint32 SILITHYST_ALLIANCE = 4162;
    constexpr uint32 SILITHYST_HORDE = 4168;
    constexpr uint32 OBJECTIVES[] = { 182175, 182174, 182173, 182523, 182522, 183104, 183411, 183412, 183413, 183414, 182210, 182097, 181899, 182098, 182096, SILITHYST_ALLIANCE, 189310, 179697 };

    enum Tier : uint8 { TIER_ALL = 0, TIER_GANKER, TIER_ASSASSIN, TIER_ELITE, TIER_COUNT };
    constexpr uint32 ARENA_SIZES[] = { 2, 3, 5 };
    enum Collected : uint8 { COLLECTED_MOUNTS = 1, COLLECTED_PETS, COLLECTED_TOYS, COLLECTED_RECIPES, COLLECTED_LORE, COLLECTED_BOOKS };

    constexpr uint32 SKILL_LINE_MOUNTS = 777;
    constexpr uint32 SKILL_LINE_PETS = 778;

    // The spells of the mounts, the companion pets, and the recipes (as the Professions tab knows one: a tradeskill spell), once.
    struct SpellSets
    {
        std::set<uint32> mounts;
        std::set<uint32> pets;
        std::set<uint32> recipes;
    };

    SpellSets const& Spells()
    {
        static SpellSets const sets = []()
        {
            SpellSets out;
            for (uint32 i = 0; i < sSkillLineAbilityStore.GetNumRows(); ++i)
            {
                SkillLineAbilityEntry const* ability = sSkillLineAbilityStore.LookupEntry(i);
                if (!ability)
                    continue;
                if (ability->SkillLine == SKILL_LINE_MOUNTS)
                    out.mounts.insert(ability->Spell);
                else if (ability->SkillLine == SKILL_LINE_PETS)
                    out.pets.insert(ability->Spell);
                else if (SpellInfo const* info = sSpellMgr->GetSpellInfo(ability->Spell); info && info->HasAttribute(SPELL_ATTR0_IS_TRADESKILL))
                    out.recipes.insert(ability->Spell);
            }
            return out;
        }();
        return sets;
    }

    // The guild of each tier of bounty targets, as PvP's Bounties lists them (LoadGankers in JournalTofuPvpProgress.cpp).
    std::map<uint32, Tier> BountyGuilds()
    {
        std::map<uint32, Tier> out;
#ifdef TOFU_STAT_HAS_GANKERS
        TofuAutonomousAlt::GankSettings const settings = TofuAutonomousAlt::GetGankSettings();
        if (settings.mapGankerGuildId)
            out[settings.mapGankerGuildId] = TIER_GANKER;
        if (settings.assassinGuildId)
            out[settings.assassinGuildId] = TIER_ASSASSIN;
#endif
#ifdef TOFU_STAT_HAS_ELITES
        static std::string const elites = sConfigMgr->GetOption<std::string>("Playerbots.TofuPopulation.EliteGuild", "Method", false);
        if (!elites.empty())
            if (Guild* guild = sGuildMgr->GetGuildByName(elites))
                if (TofuPopulation::IsRoleGuild(guild->GetId()))
                    out[guild->GetId()] = TIER_ELITE;
#endif
        return out;
    }

    // What the second query's rows are.
    enum Part : uint8 { PART_OBJECTIVE = 1, PART_BOUNTY, PART_RECORD, PART_TOY };
    enum Gold : uint8 { GOLD_ASMONGOLD = 1, GOLD_BLACKWATER };
    constexpr uint32 COPPER_PER_SILVER = 100;

    void SendRecords(Player* player, std::string const& req, Account::Snapshot const& snap, QueryResult result)
    {
        std::map<uint32, Figure> objectives;
        std::array<Figure, TIER_COUNT> kills{}, deaths{};
        std::map<uint32, Figure> ranks;
        std::array<Figure, COLLECTED_BOOKS + 1> collected{};
        std::array<Figure, GOLD_BLACKWATER + 1> gold{};

        struct Bounty { uint32 guid; uint32 guild; uint32 target; uint64 kills; uint64 deaths; };
        std::vector<Bounty> bounties;
        std::map<uint32, Tier> recorded; // by target: the tier it had when the Journal recorded a kill of it

        // Every column that counts this character's records.
        auto each = [&snap](uint32 guid, auto fn)
        {
            for (uint8 col = 0; col < COL_COUNT; ++col)
                if (snap.InView(guid, VIEWS[col]))
                    fn(col);
        };

        std::map<uint32, Tier> const guilds = BountyGuilds();
        if (result)
        {
            do
            {
                Field* f = result->Fetch();
                uint32 const guid = uint32(f[1].Get<uint64>());
                uint32 const id = uint32(f[2].Get<uint64>());
                uint64 const a = f[3].Get<uint64>();
                uint64 const b = f[4].Get<uint64>();
                switch (f[0].Get<uint64>())
                {
                    case PART_OBJECTIVE:
                        each(guid, [&, key = id == SILITHYST_HORDE ? SILITHYST_ALLIANCE : id](uint8 col) { objectives[key][col] += a; });
                        break;
                    case PART_BOUNTY:
                        bounties.push_back({ guid, id, uint32(f[5].Get<uint64>()), a, b });
                        break;
                    case PART_RECORD:
                        if (b == Account::KIND_ARENA_RANK && a)
                            each(guid, [&](uint8 col)
                            {
                                uint64& best = ranks[id][col];
                                best = best ? std::min(best, a) : a;
                            });
                        else if (b == Account::KIND_BOUNTY_TARGET && id % 4 < Goals::BOUNTY_KINDS)
                        {
                            Tier const tier = Tier(TIER_GANKER + id % 4);
                            auto const [itr, fresh] = recorded.emplace(id / 4, tier);
                            if (!fresh)
                                itr->second = std::min(itr->second, tier);
                        }
                        else if (b == Account::KIND_GOLD_LOST)
                            each(guid, [&](uint8 col) { gold[GOLD_ASMONGOLD][col] += a * COPPER_PER_SILVER; });
                        else if (b == Account::KIND_LOAN_REPAID)
                            each(guid, [&](uint8 col) { gold[GOLD_BLACKWATER][col] += a; });
                        break;
                    case PART_TOY:
                        // A slot belongs to the account, also when the character that filled it is gone.
                        if (Collections::TofuIsToy(id))
                        {
                            ++collected[COLLECTED_TOYS][COL_ACCOUNT];
                            each(guid, [&](uint8 col)
                            {
                                if (col != COL_ACCOUNT)
                                    ++collected[COLLECTED_TOYS][col];
                            });
                        }
                        break;
                    default:
                        break;
                }
            } while (result->NextRow());
        }

        for (Bounty const& bounty : bounties)
        {
            Tier tier = TIER_ALL;
            if (auto const now = guilds.find(bounty.guild); now != guilds.end())
                tier = now->second;
            else if (auto const then = recorded.find(bounty.target); then != recorded.end())
                tier = then->second;
            each(bounty.guid, [&](uint8 col)
            {
                kills[TIER_ALL][col] += bounty.kills;
                deaths[TIER_ALL][col] += bounty.deaths;
                if (tier != TIER_ALL)
                {
                    kills[tier][col] += bounty.kills;
                    deaths[tier][col] += bounty.deaths;
                }
            });
        }

        SpellSets const& spells = Spells();
        for (auto const& [spell, who] : snap.done[Account::KIND_SPELL])
        {
            uint8 const what = spells.mounts.count(spell) ? COLLECTED_MOUNTS : spells.pets.count(spell) ? COLLECTED_PETS : COLLECTED_RECIPES;
            for (uint8 col = 0; col < COL_COUNT; ++col)
                collected[what][col] += snap.Has(Account::KIND_SPELL, spell, VIEWS[col]) ? 1 : 0;
        }
        for (auto const& [kind, what] : { std::pair<Account::Kind, uint8>(Account::KIND_LORE, COLLECTED_LORE), std::pair<Account::Kind, uint8>(Account::KIND_BOOK, COLLECTED_BOOKS) })
            for (auto const& [id, who] : snap.done[kind])
                for (uint8 col = 0; col < COL_COUNT; ++col)
                    collected[what][col] += snap.Has(kind, id, VIEWS[col]) ? 1 : 0;

        std::vector<std::string> rows;
        auto add = [&rows](char key, uint32 id, Figure const& f, std::string const& name = "")
        {
            rows.push_back(Acore::StringFormat("{}{},{},{},{},{}", key, id, f[COL_CHARACTER], f[COL_ALLIANCE], f[COL_HORDE], f[COL_ACCOUNT]) + (name.empty() ? "" : "," + Escape(name)));
        };
        for (uint32 id : OBJECTIVES)
            add('O', id, objectives[id], Goals::ObjectiveName(id));
        for (uint8 tier = 0; tier < TIER_COUNT; ++tier)
        {
            add('K', tier, kills[tier]);
            add('X', tier, deaths[tier]);
        }
        for (uint32 size : ARENA_SIZES)
            add('R', size, ranks[size]);
        for (uint8 what = COLLECTED_MOUNTS; what <= COLLECTED_BOOKS; ++what)
            add('C', what, collected[what]);
        for (uint8 what = GOLD_ASMONGOLD; what <= GOLD_BLACKWATER; ++what)
            add('M', what, gold[what]);
        Send(player, "STATJR:" + req + ":" + std::to_string(rows.size()));
        SendRows(player, "STATJD:" + req, rows);
        Send(player, "STATJE:" + req);
    }

    void HandleRecords(Player* player, std::string const& req)
    {
        SpellSets const& spells = Spells();
        std::vector<uint32> known(spells.mounts.begin(), spells.mounts.end());
        known.insert(known.end(), spells.pets.begin(), spells.pets.end());
        known.insert(known.end(), spells.recipes.begin(), spells.recipes.end());
        Account::Request request = { { Account::KIND_LORE, {} }, { Account::KIND_BOOK, {} } };
        if (!known.empty())
            request.push_back({ Account::KIND_SPELL, std::move(known) });
        Account::Load(player, std::move(request), [req](Player* viewer, Account::Snapshot const& loaded)
        {
            if (!viewer)
                return;
            auto snap = std::make_shared<Account::Snapshot>(loaded);
            std::string guids;
            for (Account::Character const& c : snap->characters)
                guids += (guids.empty() ? "" : ",") + std::to_string(c.guid);
            if (guids.empty())
                guids = std::to_string(snap->viewer);
            // Part, character, id (objective, the target's guild, a record's id, item), two figures (bounties: kills and deaths; records: count and kind), and a bounty's target.
            std::string const query = Acore::StringFormat(
                "SELECT CAST({0} AS UNSIGNED), CAST(`guid` AS UNSIGNED), CAST(`objective` AS UNSIGNED), CAST(`captures` AS UNSIGNED), CAST(0 AS UNSIGNED), CAST(0 AS UNSIGNED) FROM `mod_forever_journal_tofu_pvp_objectives` WHERE `guid` IN ({4}) "
                "UNION ALL SELECT CAST({1} AS UNSIGNED), CAST(k.`guid` AS UNSIGNED), CAST(IFNULL(gm.`guildid`, 0) AS UNSIGNED), CAST(k.`kills` AS UNSIGNED), CAST(k.`deaths` AS UNSIGNED), CAST(k.`ganker` AS UNSIGNED) FROM `mod_forever_journal_tofu_pvp_kills` k LEFT JOIN `guild_member` gm ON gm.`guid` = k.`ganker` WHERE k.`guid` IN ({4}) "
                "UNION ALL SELECT CAST({2} AS UNSIGNED), CAST(`guid` AS UNSIGNED), CAST(`id` AS UNSIGNED), CAST(`count` AS UNSIGNED), CAST(`kind` AS UNSIGNED), CAST(0 AS UNSIGNED) FROM `mod_forever_journal_tofu_account_record` WHERE `guid` IN ({4}) AND `kind` IN ({5}, {6}, {7}, {8}) "
                "UNION ALL SELECT CAST({3} AS UNSIGNED), CAST(`depositor` AS UNSIGNED), CAST(`item` AS UNSIGNED), CAST(1 AS UNSIGNED), CAST(0 AS UNSIGNED), CAST(0 AS UNSIGNED) FROM `mod_forever_journal_tofu_collections_trophy` WHERE `account` = {9}",
                uint32(PART_OBJECTIVE), uint32(PART_BOUNTY), uint32(PART_RECORD), uint32(PART_TOY), guids, uint32(Account::KIND_ARENA_RANK), uint32(Account::KIND_BOUNTY_TARGET), uint32(Account::KIND_GOLD_LOST), uint32(Account::KIND_LOAN_REPAID), viewer->GetSession()->GetAccountId());
            // This callback runs on the same session, so the session outlives it; the character may have changed.
            WorldSession* session = viewer->GetSession();
            session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(query).WithCallback([session, req, snap](QueryResult result)
            {
                Player* asker = session->GetPlayer();
                if (asker && asker->GetGUID().GetCounter() == snap->viewer)
                    SendRecords(asker, req, *snap, result);
            }));
        });
    }

    // ---- what the core leaves uncounted ----

    // Random and add-class bots are left out, as in the Journal's other records.
    bool Counted(Player* player)
    {
        return player && Account::Tracked(player);
    }

    // The core's calls for these are commented out in Unit::DealDamage and DealHeal, and it counts damage and healing done only in battlegrounds, so those two are added here only outside them. A pet's or totem's damage is its owner's, as are a totem's heals.
    class JournalTofuStatisticsCombat : public UnitScript
    {
    public:
        JournalTofuStatisticsCombat() : UnitScript("JournalTofuStatisticsCombat", true, { UNITHOOK_ON_DAMAGE, UNITHOOK_ON_HEAL }) { }

        void OnDamage(Unit* attacker, Unit* victim, uint32& damage) override
        {
            if (!damage || !victim || !Journal::GetConfig().enabled)
                return;
            if (attacker && attacker != victim)
                if (Player* dealer = attacker->GetCharmerOrOwnerPlayerOrPlayerItself(); Counted(dealer))
                {
                    dealer->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_HIGHEST_HIT_DEALT, damage);
                    if (!dealer->GetBattleground())
                        dealer->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_DAMAGE_DONE, damage, 0, victim);
                }
            if (Player* target = victim->ToPlayer(); Counted(target))
            {
                target->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_HIGHEST_HIT_RECEIVED, damage);
                target->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_TOTAL_DAMAGE_RECEIVED, std::min(damage, target->GetHealth()));
            }
        }

        // gain is what the heal restored: overheal is not counted.
        void OnHeal(Unit* healer, Unit* victim, uint32& gain) override
        {
            if (int32(gain) <= 0 || !Journal::GetConfig().enabled)
                return;
            Unit* unit = healer;
            if (healer && healer->IsCreature() && healer->ToCreature()->IsTotem())
                unit = healer->GetOwner();
            if (unit)
                if (Player* caster = unit->ToPlayer(); Counted(caster))
                {
                    caster->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_HIGHEST_HEAL_CASTED, gain);
                    if (!caster->InBattleground())
                        caster->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_HEALING_DONE, gain, 0, victim);
                }
            if (Player* target = victim ? victim->ToPlayer() : nullptr; Counted(target))
            {
                target->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_TOTAL_HEALING_RECEIVED, gain);
                target->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_HIGHEST_HEALING_RECEIVED, gain);
            }
        }
    };

    void HandleStatistics(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& /*args*/)
    {
        if (command == "STATJ")
        {
            HandleRecords(player, req);
            return;
        }
        if (command != "STAT")
        {
            SendError(player, req, "unknown");
            return;
        }
        Counters::Load(player, [req](Player* viewer, Counters::Table const& counters) { SendStatistics(viewer, req, counters); });
    }
}

void AddJournalTofuStatistics()
{
    Journal::RegisterCommand("STAT", HandleStatistics, 2.0f);
    new JournalTofuStatisticsCombat();
}
