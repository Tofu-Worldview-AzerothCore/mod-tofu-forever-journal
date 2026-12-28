/*
 * mod-forever-journal, Tofu Worldview fork: adds up what an account's characters of one faction did for the shared PvP achievements, and gives each one to those who worked on it once the side has reached it (JournalTofuWarEffort.h).
 *
 * The numbers: each character keeps its own progress in the core's criteria, as ever, and a side's is their sum. Bounties and Giant-killing are the exception: a target counts once whoever killed it, and kills of the same target add up, so those come from the records (Record, Goals::WarCounts).
 * A criterion's progress goes once its achievement is earned (AchievementMgr::CompletedAchievement), so the sum only means something while nobody of the side has the achievement; after that Sync brings it to the others, and nothing is given here.
 *
 * Offline characters are read once, when the first of the account logs in, and kept until the last one leaves; a character's last numbers are kept when it logs out. Online ones are read on the world thread, after the maps have updated, every LOOK_MS while something changed and every IDLE_MS otherwise (the bounty guilds change too).
 *
 * Who gets it: every online character of the side that lacks it and has a part in it. It is earned, not a copy, so it is a source for Sync.
 *
 * Released under the MIT License.
 */

#include "JournalTofuWarEffort.h"
#include "AchievementMgr.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "GameTime.h"
#include "Journal.h"
#include "JournalAccount.h"
#include "JournalTofuGoals.h"
#include "JournalTofuProgressRules.h"
#include "JournalTofuPvpProgress.h"
#include "Log.h"
#include "ObjectAccessor.h"
#include "Player.h"
#include "PlayerScript.h"
#include "QueryResult.h"
#include "StringFormat.h"
#include "WorldScript.h"
#include "WorldSession.h"
#include <atomic>
#include <map>
#include <mutex>
#include <set>
#include <string>
#include <utility>
#include <vector>

namespace
{
    using namespace Journal;
    using namespace Journal::WarEffort;

    constexpr uint32 LOOK_MS = 5000;
    constexpr uint32 IDLE_MS = 60000;
    constexpr uint32 READY_MS = 6000;   // after a login: JournalTofuGoals.cpp's own check runs after 3 s

    AchievementCriteriaEntryList const* CriteriaOf(AchievementEntry const* ach)
    {
        return sAchievementMgr->GetAchievementCriteriaByAchievement(ach->refAchievement ? ach->refAchievement : ach->ID);
    }

    bool IsDeed(uint32 type)
    {
        switch (type)
        {
            case ACHIEVEMENT_CRITERIA_TYPE_KILL_CREATURE:
            case ACHIEVEMENT_CRITERIA_TYPE_WIN_BG:
            case ACHIEVEMENT_CRITERIA_TYPE_COMPLETE_QUEST:
            case ACHIEVEMENT_CRITERIA_TYPE_BE_SPELL_TARGET:
            case ACHIEVEMENT_CRITERIA_TYPE_CAST_SPELL:
            case ACHIEVEMENT_CRITERIA_TYPE_BG_OBJECTIVE_CAPTURE:
            case ACHIEVEMENT_CRITERIA_TYPE_HONORABLE_KILL_AT_AREA:
            case ACHIEVEMENT_CRITERIA_TYPE_WIN_ARENA:
            case ACHIEVEMENT_CRITERIA_TYPE_HONORABLE_KILL:
            case ACHIEVEMENT_CRITERIA_TYPE_WIN_RATED_ARENA:
            case ACHIEVEMENT_CRITERIA_TYPE_LOOT_ITEM:
            case ACHIEVEMENT_CRITERIA_TYPE_HK_CLASS:
            case ACHIEVEMENT_CRITERIA_TYPE_HK_RACE:
            case ACHIEVEMENT_CRITERIA_TYPE_GET_KILLING_BLOWS:
            case ACHIEVEMENT_CRITERIA_TYPE_SPECIAL_PVP_KILL:
            case ACHIEVEMENT_CRITERIA_TYPE_WIN_DUEL:
            case ACHIEVEMENT_CRITERIA_TYPE_EARN_HONORABLE_KILL:
                return true;
            default:
                return false;
        }
    }

    constexpr uint32 FIRST_OWN = 60000;   // from here on the server's own, whose made-up criteria say nothing about what they count

    bool Pooled(AchievementEntry const* ach)
    {
        if (ach->flags & (ACHIEVEMENT_FLAG_COUNTER | ACHIEVEMENT_FLAG_HIDDEN))
            return false;
        if (ach->ID >= FIRST_OWN)
            return Goals::IsWarSum(ach->ID) || Goals::IsWarRecord(ach->ID);
        AchievementCriteriaEntryList const* criteria = PvpProgress::IsPvp(ach->ID) ? CriteriaOf(ach) : nullptr;
        if (!criteria)
            return false;
        std::vector<Rules::Asked> asked;
        for (AchievementCriteriaEntry const* c : *criteria)
        {
            Rules::Asked a;
            a.deed = IsDeed(c->requiredType);
            a.resets = c->timeLimit != 0;
            for (auto const& r : c->additionalRequirements)
                a.resets = a.resets || r.additionalRequirement_type != 0;
            a.number = c->raw.count;
            asked.push_back(a);
        }
        return Rules::Pools(asked, ach->count);
    }

    // ---- the achievements, once ----

    struct Shared
    {
        std::vector<AchievementEntry const*> achievements;
        std::unordered_set<uint32> ids;
        std::vector<AchievementCriteriaEntry const*> sums;   // the criteria that add up; those of the records are not here
        std::vector<bool> isSum;                             // by criterion
    };

    std::atomic<bool> sBuilt{false};

    Shared const& All()
    {
        static Shared const shared = []
        {
            Shared out;
            out.isSum.resize(sAchievementCriteriaStore.GetNumRows());
            for (uint32 id = 0; id < sAchievementStore.GetNumRows(); ++id)
            {
                AchievementEntry const* ach = sAchievementStore.LookupEntry(id);
                if (!ach || !Pooled(ach) || !CriteriaOf(ach))
                    continue;
                out.achievements.push_back(ach);
                out.ids.insert(id);
                if (Goals::IsWarRecord(id))
                    continue;
                for (AchievementCriteriaEntry const* c : *CriteriaOf(ach))
                    if (!out.isSum[c->ID])
                    {
                        out.isSum[c->ID] = true;
                        out.sums.push_back(c);
                    }
            }
            LOG_INFO("module", "mod-forever-journal: {} PvP achievements are shared by a faction's characters, over {} criteria that add up", out.achievements.size(), out.sums.size());
            return out;
        }();
        sBuilt.store(true, std::memory_order_release);
        return shared;
    }

    // ---- the accounts with someone online ----

    using Numbers = std::unordered_map<uint32, uint64>;   // by criterion

    struct Member
    {
        TeamId team = TEAM_ALLIANCE;
        bool online = false;
        uint32 readyAt = 0;
        Numbers sums;
        Record record;
        std::unordered_set<uint32> has;   // shared achievements it has
    };

    struct AccountState
    {
        std::unordered_map<uint32, Member> members;
        bool dirty = true;
        bool looked = false;
        uint32 lookedAt = 0;
        std::array<Numbers, 2> side;                  // by team
        std::unordered_map<uint32, Numbers> own;      // each online character's part
    };

    std::mutex sLock;
    std::unordered_map<uint32, AccountState> sAccounts;

    uint32 Now()
    {
        return uint32(GameTime::GetGameTimeMS().count());
    }

    TeamId SideOf(TeamId team)
    {
        return team == TEAM_HORDE ? TEAM_HORDE : TEAM_ALLIANCE;
    }

    template <typename List, typename IdOf>
    std::string Ids(List const& list, IdOf idOf)
    {
        std::string out;
        for (auto const& entry : list)
            out += (out.empty() ? "" : ",") + std::to_string(idOf(entry));
        return out;
    }

    // Every other character of an account, from the tables. Waited for, as JournalTofuGoals.cpp's LoadCounts: altbots' sessions answer no asynchronous query. Once per account, when its first character logs in.
    std::unordered_map<uint32, Member> LoadMembers(uint32 account, uint32 except)
    {
        std::unordered_map<uint32, Member> out;
        std::string const owned = Acore::StringFormat("c.`account` = {} AND c.`deleteInfos_Name` IS NULL AND c.`guid` <> {}", account, except);
        std::string const criteria = Ids(All().sums, [](AchievementCriteriaEntry const* c) { return c->ID; });
        std::string const achievements = Ids(All().achievements, [](AchievementEntry const* a) { return a->ID; });
        QueryResult result = CharacterDatabase.Query(
            "SELECT CAST(0 AS UNSIGNED), CAST(c.`guid` AS UNSIGNED), CAST(c.`race` AS UNSIGNED), CAST(0 AS UNSIGNED) FROM `characters` c WHERE {} "
            "UNION ALL SELECT CAST(1 AS UNSIGNED), CAST(c.`guid` AS UNSIGNED), CAST(p.`criteria` AS UNSIGNED), CAST(p.`counter` AS UNSIGNED) FROM `character_achievement_progress` p JOIN `characters` c ON c.`guid` = p.`guid` WHERE {} AND p.`criteria` IN ({}) "
            "UNION ALL SELECT CAST(2 AS UNSIGNED), CAST(c.`guid` AS UNSIGNED), CAST(a.`achievement` AS UNSIGNED), CAST(0 AS UNSIGNED) FROM `character_achievement` a JOIN `characters` c ON c.`guid` = a.`guid` WHERE {} AND a.`achievement` IN ({}) "
            "UNION ALL SELECT CAST(3 AS UNSIGNED), CAST(c.`guid` AS UNSIGNED), CAST(k.`ganker` AS UNSIGNED), CAST(k.`kills` AS UNSIGNED) FROM `mod_forever_journal_tofu_pvp_kills` k JOIN `characters` c ON c.`guid` = k.`guid` WHERE {} AND k.`kills` > 0 "
            "UNION ALL SELECT CAST(4 AS UNSIGNED), CAST(c.`guid` AS UNSIGNED), CAST(r.`id` AS UNSIGNED), CAST(r.`kind` AS UNSIGNED) FROM `mod_forever_journal_tofu_account_record` r JOIN `characters` c ON c.`guid` = r.`guid` WHERE {} AND r.`kind` IN ({}, {})",
            owned, owned, criteria.empty() ? "0" : criteria, owned, achievements.empty() ? "0" : achievements, owned, owned, uint32(Account::KIND_BOUNTY_TARGET), uint32(Account::KIND_BIGGER_VICTIM));
        if (!result)
            return out;
        do
        {
            Field* f = result->Fetch();
            uint64 const part = f[0].Get<uint64>();
            uint32 const id = uint32(f[2].Get<uint64>());
            uint64 const value = f[3].Get<uint64>();
            Member& m = out[uint32(f[1].Get<uint64>())];
            if (part == 0)
                m.team = SideOf(Player::TeamIdForRace(uint8(id)));
            else if (part == 1)
                m.sums[id] = value;
            else if (part == 2)
                m.has.insert(id);
            else if (part == 3)
                m.record.killsOf[id] = uint32(value);
            else if (value == Account::KIND_BOUNTY_TARGET)
                m.record.targets.insert(id);
            else
                m.record.bigger.insert(id);
        } while (result->NextRow());
        return out;
    }

    // An online character's own numbers. On its own thread, or on the world thread between the maps' updates.
    void ReadOnline(Player* player, Member& m)
    {
        m.team = SideOf(player->GetTeamId(true));
        m.sums.clear();
        if (AchievementMgr* mgr = player->GetAchievementMgr())
            for (AchievementCriteriaEntry const* c : All().sums)
                if (CriteriaProgress const* progress = mgr->GetCriteriaProgress(c); progress && progress->counter)
                    m.sums[c->ID] = progress->counter;
        m.has.clear();
        for (AchievementEntry const* ach : All().achievements)
            if (player->HasAchieved(ach->ID))
                m.has.insert(ach->ID);
        // Gone already when the goals' script heard of the logout first; then what the last look saw stays.
        Record record;
        if (Goals::WarRecord(player->GetGUID().GetCounter(), record))
            m.record = std::move(record);
    }

    Numbers NumbersOf(TeamId team, Numbers sums, Record const& record)
    {
        Goals::WarCounts(team, record, [&sums](uint32 criterion, uint32 value) { sums[criterion] = value; });
        return sums;
    }

    Rules::State StateIn(AchievementEntry const* ach, Numbers const& numbers)
    {
        std::vector<Rules::Part> parts;
        if (AchievementCriteriaEntryList const* criteria = CriteriaOf(ach))
            for (AchievementCriteriaEntry const* c : *criteria)
            {
                auto itr = numbers.find(c->ID);
                parts.push_back({ itr != numbers.end() ? itr->second : 0, Progress::Rules::Need(false, false, c->raw.count) });
            }
        return Rules::StateOf(parts, ach->count, (ach->flags & ACHIEVEMENT_FLAG_SUMM) != 0);
    }

    struct Grant { uint32 guid; AchievementEntry const* ach; };

    // Adds up both sides of an account again, and says who is to get what.
    void Look(AccountState& state, std::vector<Grant>& grants)
    {
        bool waiting = false;
        for (auto& [guid, m] : state.members)
        {
            if (!m.online)
                continue;
            Player* player = ObjectAccessor::FindPlayerByLowGUID(guid);
            if (player && player->IsInWorld() && !player->IsBeingTeleported() && int32(Now() - m.readyAt) >= 0)
                ReadOnline(player, m);
            else
                waiting = true;
        }
        std::array<Record, 2> records;
        for (Numbers& side : state.side)
            side.clear();
        state.own.clear();
        for (auto const& [guid, m] : state.members)
        {
            for (auto const& [criterion, value] : m.sums)
                state.side[m.team][criterion] += value;
            records[m.team].Add(m.record);
            if (m.online)
                state.own[guid] = NumbersOf(m.team, m.sums, m.record);
        }
        for (TeamId team : { TEAM_ALLIANCE, TEAM_HORDE })
        {
            state.side[team] = NumbersOf(team, std::move(state.side[team]), records[team]);
            for (AchievementEntry const* ach : All().achievements)
            {
                if (ach->requiredFaction != ACHIEVEMENT_FACTION_ANY && ach->requiredFaction != (team == TEAM_HORDE ? ACHIEVEMENT_FACTION_HORDE : ACHIEVEMENT_FACTION_ALLIANCE))
                    continue;
                if (!StateIn(ach, state.side[team]).Done())
                    continue;
                if (std::any_of(state.members.begin(), state.members.end(), [&](auto const& e) { return e.second.team == team && e.second.has.count(ach->ID); }))
                    continue;
                for (auto const& [guid, m] : state.members)
                {
                    if (!m.online || m.team != team)
                        continue;
                    Numbers const& own = state.own[guid];
                    AchievementCriteriaEntryList const& criteria = *CriteriaOf(ach);
                    // "Every target" says only done or not, so there a part is any kill of a bounty target.
                    bool const part = Goals::IsEveryBounty(ach->ID) ? !m.record.targets.empty() : std::any_of(criteria.begin(), criteria.end(), [&](AchievementCriteriaEntry const* c) { auto itr = own.find(c->ID); return itr != own.end() && itr->second; });
                    if (part)
                        grants.push_back({ guid, ach });
                }
            }
        }
        state.looked = state.looked || !waiting;
        state.lookedAt = Now();
        state.dirty = waiting;
    }

    void Mark(Player* player)
    {
        std::lock_guard<std::mutex> guard(sLock);
        if (auto itr = sAccounts.find(player->GetSession()->GetAccountId()); itr != sAccounts.end())
            itr->second.dirty = true;
    }

    class JournalTofuWarEffortPlayer : public PlayerScript
    {
    public:
        JournalTofuWarEffortPlayer() : PlayerScript("JournalTofuWarEffortPlayer", { PLAYERHOOK_ON_LOGIN, PLAYERHOOK_ON_LOGOUT, PLAYERHOOK_ON_CRITERIA_PROGRESS }) { }

        void OnPlayerLogin(Player* player) override
        {
            if (!GetConfig().enabled || !Account::Tracked(player))
                return;
            uint32 const account = player->GetSession()->GetAccountId();
            uint32 const guid = player->GetGUID().GetCounter();
            bool known;
            {
                std::lock_guard<std::mutex> guard(sLock);
                known = sAccounts.count(account) != 0;
            }
            std::unordered_map<uint32, Member> members;
            if (!known)
                members = LoadMembers(account, guid);
            std::lock_guard<std::mutex> guard(sLock);
            AccountState& state = sAccounts[account];
            for (auto& [other, m] : members)
                state.members.emplace(other, std::move(m));   // one that came online meanwhile stays
            Member& me = state.members[guid];
            me.team = SideOf(player->GetTeamId(true));
            me.online = true;
            me.readyAt = Now() + READY_MS;
            state.dirty = true;
        }

        void OnPlayerLogout(Player* player) override
        {
            if (!sBuilt.load(std::memory_order_acquire) || !player->GetSession())
                return;
            std::lock_guard<std::mutex> guard(sLock);
            auto itr = sAccounts.find(player->GetSession()->GetAccountId());
            if (itr == sAccounts.end())
                return;
            auto me = itr->second.members.find(player->GetGUID().GetCounter());
            if (me == itr->second.members.end())
                return;
            ReadOnline(player, me->second);
            me->second.online = false;
            itr->second.dirty = true;
            if (std::none_of(itr->second.members.begin(), itr->second.members.end(), [](auto const& e) { return e.second.online; }))
                sAccounts.erase(itr);
        }

        // Map threads, for every count that changes, random bots' too: the criterion first.
        void OnPlayerCriteriaProgress(Player* player, AchievementCriteriaEntry const* criteria) override
        {
            if (sBuilt.load(std::memory_order_acquire) && All().isSum[criteria->ID] && Account::Tracked(player))
                Mark(player);
        }
    };

    class JournalTofuWarEffortWorld : public WorldScript
    {
    public:
        JournalTofuWarEffortWorld() : WorldScript("JournalTofuWarEffortWorld", { WORLDHOOK_ON_UPDATE }) { }

        // The map threads have finished their update here, so characters may be read.
        void OnUpdate(uint32 diff) override
        {
            _since += diff;
            if (_since < LOOK_MS || !GetConfig().enabled || !sBuilt.load(std::memory_order_acquire))
                return;
            _since = 0;
            std::vector<Grant> grants;
            {
                std::lock_guard<std::mutex> guard(sLock);
                for (auto& [account, state] : sAccounts)
                    if (state.dirty || Now() - state.lookedAt >= IDLE_MS)
                        Look(state, grants);
            }
            // Outside the lock: what an achievement completes raises other criteria, which mark the account.
            for (Grant const& g : grants)
            {
                Player* player = ObjectAccessor::FindPlayerByLowGUID(g.guid);
                // In GM mode the core gives no achievement, and says so in chat for each; the next look counts it.
                if (!player || !player->IsInWorld() || player->IsGameMaster() || player->HasAchieved(g.ach->ID))
                    continue;
                player->CompletedAchievement(g.ach);
                if (player->HasAchieved(g.ach->ID))
                    LOG_INFO("module", "mod-forever-journal: {} got achievement {}, reached by its account's characters of one faction together", player->GetName(), g.ach->ID);
            }
        }

    private:
        uint32 _since = 0;
    };
}

namespace Journal::WarEffort
{
    void Record::Add(Record const& other)
    {
        for (auto const& [target, kills] : other.killsOf)
            killsOf[target] += kills;
        targets.insert(other.targets.begin(), other.targets.end());
        bigger.insert(other.bigger.begin(), other.bigger.end());
    }

    bool Is(uint32 achievement)
    {
        return All().ids.count(achievement) != 0;
    }

    Table TableOf(Player* viewer)
    {
        Table out;
        if (!viewer || !viewer->GetSession())
            return out;
        std::lock_guard<std::mutex> guard(sLock);
        auto itr = sAccounts.find(viewer->GetSession()->GetAccountId());
        if (itr == sAccounts.end() || !itr->second.looked)
            return out;
        out.ready = true;
        for (TeamId team : { TEAM_ALLIANCE, TEAM_HORDE })
            for (auto const& [criterion, value] : itr->second.side[team])
                out.criteria[criterion][team == TEAM_HORDE ? HORDE : ALLIANCE] = value;
        if (auto own = itr->second.own.find(viewer->GetGUID().GetCounter()); own != itr->second.own.end())
            for (auto const& [criterion, value] : own->second)
                out.criteria[criterion][OWN] = value;
        return out;
    }

    Rules::State StateOf(AchievementEntry const* ach, Table const& table, uint8 side)
    {
        Numbers numbers;
        if (AchievementCriteriaEntryList const* criteria = CriteriaOf(ach))
            for (AchievementCriteriaEntry const* c : *criteria)
                if (auto itr = table.criteria.find(c->ID); itr != table.criteria.end())
                    numbers[c->ID] = itr->second[side];
        return StateIn(ach, numbers);
    }

    void Changed(Player* player)
    {
        if (player && player->GetSession())
            Mark(player);
    }
}

void AddJournalTofuWarEffort()
{
    new JournalTofuWarEffortPlayer();
    new JournalTofuWarEffortWorld();
}
