// Tofu Worldview fork: see JournalTofuQuestEnds.h.
#include "JournalTofuQuestEnds.h"
#include "Journal.h"
#include "ConditionMgr.h"
#include "DBCStores.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "QuestDef.h"
#include "ReputationMgr.h"
#include "SpellInfo.h"
#include "SpellMgr.h"
#include <algorithm>
#include <cstdlib>
#include <map>
#include <set>

namespace Journal::Quests
{
    namespace
    {
        constexpr uint32 STAGE_QUEST_FIRST = 66000, STAGE_QUEST_LAST = 66100; // mod-individual-progression's hidden quests: stages, which JournalQuests.cpp reads itself
        constexpr int32 RANK_STARTS[] = { -42000, -6000, -3000, 0, 3000, 9000, 21000, 42000 }; // hated to exalted
        constexpr uint32 ALL_RANKS = 0xFF;

        bool IsStageQuest(uint32 id) { return id >= STAGE_QUEST_FIRST && id <= STAGE_QUEST_LAST; }

        // Hidden marker quests that spells turn in (granted) and take back (cleared): by quest id, the quests whose reward casts such a spell.
        struct Markers
        {
            std::map<uint32, std::vector<uint32>> granted, cleared;
        };

        Markers const& Marks()
        {
            static Markers const marks = []()
            {
                Markers out;
                std::map<uint32, std::vector<uint32>> casters; // spell id -> the quests that cast it at the turn-in
                for (auto const& [id, q] : sObjectMgr->GetQuestTemplates())
                    if (uint32 spell = q->GetRewSpellCast() > 0 ? uint32(q->GetRewSpellCast()) : q->GetRewSpell())
                        casters[spell].push_back(id);
                for (uint32 spell = 0; spell < sSpellMgr->GetSpellInfoStoreSize(); ++spell)
                    if (SpellInfo const* info = sSpellMgr->GetSpellInfo(spell))
                        for (auto const& effect : info->GetEffects())
                            if (effect.Effect == SPELL_EFFECT_QUEST_COMPLETE || effect.Effect == SPELL_EFFECT_CLEAR_QUEST)
                            {
                                std::vector<uint32>& list = (effect.Effect == SPELL_EFFECT_CLEAR_QUEST ? out.cleared : out.granted)[uint32(effect.MiscValue)];
                                if (auto itr = casters.find(spell); itr != casters.end())
                                    list.insert(list.end(), itr->second.begin(), itr->second.end());
                            }
                for (auto* map : { &out.granted, &out.cleared })
                    for (auto& [id, list] : *map)
                        std::sort(list.begin(), list.end());
                return out;
            }();
            return marks;
        }

        Quest const* FirstOf(std::map<uint32, std::vector<uint32>> const& map, uint32 id, std::function<bool(Quest const*)> const& mine)
        {
            if (auto itr = map.find(id); itr != map.end())
                for (uint32 other : itr->second)
                    if (Quest const* q = sObjectMgr->GetQuestTemplate(other); q && mine(q))
                        return q;
            return nullptr;
        }

        // A quest that stays turned in: the core's conditions never count a repeatable one as rewarded, and a seasonal one only for its year, and a spell takes some back.
        bool Stays(Quest const* q)
        {
            return q && !q->IsRepeatable() && !q->IsSeasonal() && !Marks().cleared.contains(q->GetQuestId());
        }

        bool IsCity(uint32 faction)
        {
            constexpr uint32 CITIES[] = { 47, 54, 68, 69, 72, 76, 81, 530, 911, 930 };
            return std::find(std::begin(CITIES), std::end(CITIES), faction) != std::end(CITIES);
        }

        // Whether a condition holds in a state of the quest it asks about.
        bool HoldsIn(Condition const& c, QuestStatus status)
        {
            bool holds = false;
            switch (c.ConditionType)
            {
                case CONDITION_QUESTREWARDED: holds = status == QUEST_STATUS_REWARDED; break;
                case CONDITION_QUESTTAKEN: holds = status == QUEST_STATUS_INCOMPLETE; break;
                case CONDITION_QUEST_COMPLETE: holds = status == QUEST_STATUS_COMPLETE; break;
                case CONDITION_QUEST_NONE: holds = status == QUEST_STATUS_NONE; break;
                case CONDITION_QUESTSTATE: holds = (c.ConditionValue2 & (1u << status)) != 0; break;
                default: break;
            }
            return holds != c.NegativeCondition;
        }

        bool AsksAboutQuest(Condition const& c)
        {
            return c.ConditionType == CONDITION_QUESTREWARDED || c.ConditionType == CONDITION_QUESTTAKEN || c.ConditionType == CONDITION_QUEST_COMPLETE
                || c.ConditionType == CONDITION_QUEST_NONE || c.ConditionType == CONDITION_QUESTSTATE;
        }

        // The conditions of a quest by their alternatives: every one of a group has to hold, and one group is enough. A reference to a shared list says nothing here.
        std::map<uint32, std::vector<Condition const*>> Alternatives(Quest const* q)
        {
            std::map<uint32, std::vector<Condition const*>> groups;
            for (Condition const* c : sConditionMgr->GetConditionsForNotGroupedEntry(CONDITION_SOURCE_TYPE_QUEST_AVAILABLE, q->GetQuestId()))
                if (c)
                {
                    std::vector<Condition const*>& group = groups[c->ElseGroup];
                    if (!c->ReferenceId)
                        group.push_back(c);
                }
            return groups;
        }

        void AddOnce(std::vector<QuestEnd>& out, QuestEnd const& end)
        {
            if (std::find(out.begin(), out.end(), end) == out.end())
                out.push_back(end);
        }

        std::string FactionName(uint32 id)
        {
            FactionEntry const* f = sFactionStore.LookupEntry(id);
            return f ? std::string(DbcString(f->name)) : std::string("a faction");
        }
    }

    Quest const* GrantedBy(uint32 id, std::function<bool(Quest const*)> const& mine)
    {
        return FirstOf(Marks().granted, id, mine);
    }

    std::string CityOf(Quest const* q)
    {
        // The titles that quests of more than one city share.
        static std::set<std::string> const shared = []()
        {
            std::map<std::string, std::set<uint32>> cities;
            for (auto const& [id, other] : sObjectMgr->GetQuestTemplates())
                if (IsCity(other->RewardFactionId[0]))
                    cities[other->GetTitle()].insert(other->RewardFactionId[0]);
            std::set<std::string> out;
            for (auto const& [title, factions] : cities)
                if (factions.size() > 1)
                    out.insert(title);
            return out;
        }();
        return IsCity(q->RewardFactionId[0]) && shared.contains(q->GetTitle()) ? " (" + FactionName(q->RewardFactionId[0]) + ")" : std::string();
    }

    std::vector<QuestEnd> FindEnds(Quest const* q)
    {
        std::vector<QuestEnd> out;
        if (uint32 target = q->GetBreadcrumbForQuestId(); target && sObjectMgr->GetQuestTemplate(target))
            out.push_back({ 'T', target, 0 });
        if (uint32 faction = q->GetRequiredMaxRepFaction())
            out.push_back({ 'R', faction, q->GetRequiredMaxRepValue() });

        // What ends every alternative.
        bool first = true;
        std::vector<QuestEnd> common;
        for (auto const& [group, conditions] : Alternatives(q))
        {
            std::vector<QuestEnd> ends;
            for (Condition const* c : conditions)
            {
                if (AsksAboutQuest(*c))
                {
                    if (!IsStageQuest(c->ConditionValue1) && c->ConditionValue1 != q->GetQuestId() && Stays(sObjectMgr->GetQuestTemplate(c->ConditionValue1)) && !HoldsIn(*c, QUEST_STATUS_REWARDED))
                        AddOnce(ends, { 'Q', c->ConditionValue1, 0 });
                }
                else if (c->ConditionType == CONDITION_REPUTATION_RANK)
                {
                    uint32 const ranks = (c->NegativeCondition ? ~c->ConditionValue2 : c->ConditionValue2) & ALL_RANKS;
                    int32 top = 7;
                    while (top >= 0 && !(ranks & (1u << top)))
                        --top;
                    if (top >= 0 && top < 7)
                        AddOnce(ends, { 'R', c->ConditionValue1, RANK_STARTS[top + 1] });
                }
            }
            if (first)
                common = ends;
            else
                common.erase(std::remove_if(common.begin(), common.end(), [&](QuestEnd const& e) { return std::find(ends.begin(), ends.end(), e) == ends.end(); }), common.end());
            first = false;
        }
        for (QuestEnd const& end : common)
            if (end.kind != 'Q' || end.id != q->GetBreadcrumbForQuestId())
                AddOnce(out, end);
        return out;
    }

    int32 HaveOf(Player* player, QuestEnd const& end)
    {
        if (end.kind == 'R')
            return player->GetReputationMgr().GetReputation(end.id);
        if (player->IsQuestRewarded(end.id))
            return 2;
        return player->GetQuestStatus(end.id) != QUEST_STATUS_NONE ? 1 : 0;
    }

    bool IsOver(Player* player, QuestEnd const& end)
    {
        int32 const have = HaveOf(player, end);
        return end.kind == 'R' ? have >= end.value : end.kind == 'T' ? have > 0 : have == 2;
    }

    std::vector<QuestNeed> FindNeeds(Player* player, Quest const* q, std::function<bool(Quest const*)> const& mine)
    {
        std::vector<QuestNeed> out;
        auto addTo = [](std::vector<QuestNeed>& list, QuestNeed need)
        {
            if (std::none_of(list.begin(), list.end(), [&](QuestNeed const& n) { return n.kind == need.kind && n.id == need.id; }))
                list.push_back(std::move(need));
        };
        auto quest = [&](uint32 id, bool log) -> QuestNeed
        {
            Quest const* other = sObjectMgr->GetQuestTemplate(id);
            // The core counts a quest that was turned in as one that is under way.
            bool const met = log ? player->GetQuestStatus(id) != QUEST_STATUS_NONE : player->IsQuestRewarded(id);
            return { log ? 'l' : 'q', id, other ? other->GetTitle() + CityOf(other) : std::string(), 0, 0, met };
        };

        // The quests before it: one is enough, but of a group with a negative number all.
        uint32 before = 0;
        bool log = false, done = false;
        for (int32 id : q->prevQuests)
        {
            uint32 const other = uint32(std::abs(id));
            Quest const* p = sObjectMgr->GetQuestTemplate(other);
            if (!p || !mine(p) || done)
                continue;
            bool const met = quest(other, id < 0).met;
            if (!before || met)
            {
                before = other;
                log = id < 0;
                done = met;
            }
        }
        if (before)
        {
            addTo(out, quest(before, log));
            if (int32 group = sObjectMgr->GetQuestTemplate(before)->GetExclusiveGroup(); group < 0)
            {
                auto range = sObjectMgr->mExclusiveQuestGroups.equal_range(group);
                for (auto itr = range.first; itr != range.second; ++itr)
                    addTo(out, quest(itr->second, log));
            }
        }
        if (uint32 faction = q->GetRequiredMinRepFaction())
        {
            int32 const have = player->GetReputationMgr().GetReputation(faction);
            addTo(out, { 'r', faction, FactionName(faction), q->GetRequiredMinRepValue(), have, have >= q->GetRequiredMinRepValue() });
        }
        if (uint32 skill = q->GetRequiredSkill())
        {
            SkillLineEntry const* line = sSkillLineStore.LookupEntry(skill);
            int32 const have = player->GetSkillValue(skill);
            addTo(out, { 's', skill, line ? std::string(DbcString(line->name)) : std::string("a profession"), int32(q->GetRequiredSkillValue()), have, have >= int32(q->GetRequiredSkillValue()) });
        }

        // Its conditions: of the alternatives this character can meet, the one with the least left to do.
        std::vector<QuestNeed> best;
        std::ptrdiff_t bestLeft = -1;
        for (auto const& [group, conditions] : Alternatives(q))
        {
            std::vector<QuestNeed> needs;
            bool possible = true;
            for (Condition const* c : conditions)
            {
                if (AsksAboutQuest(*c))
                {
                    Quest const* other = sObjectMgr->GetQuestTemplate(c->ConditionValue1);
                    if (!other || IsStageQuest(c->ConditionValue1))
                        continue;
                    if (HoldsIn(*c, QUEST_STATUS_NONE))
                    {
                        // Holds while the marker is not set: when a turn-in takes it back, that turn-in is what is asked for.
                        if (other->HasFlag(QUEST_FLAGS_TRACKING) && !HoldsIn(*c, QUEST_STATUS_REWARDED))
                            if (Quest const* lifts = FirstOf(Marks().cleared, c->ConditionValue1, mine))
                                addTo(needs, { 'h', lifts->GetQuestId(), lifts->GetTitle(), 0, 0, !player->IsQuestRewarded(c->ConditionValue1) });
                        continue;
                    }
                    if (!mine(other))
                        possible = false;
                    else if (!other->HasFlag(QUEST_FLAGS_TRACKING))
                    {
                        QuestNeed need = quest(c->ConditionValue1, !HoldsIn(*c, QUEST_STATUS_REWARDED));
                        need.met = HoldsIn(*c, player->GetQuestStatus(c->ConditionValue1));
                        addTo(needs, need);
                    }
                    else if (HoldsIn(*c, QUEST_STATUS_REWARDED))
                        if (Quest const* grants = GrantedBy(c->ConditionValue1, mine))
                            addTo(needs, { 'q', grants->GetQuestId(), grants->GetTitle(), 0, 0, player->IsQuestRewarded(c->ConditionValue1) });
                }
                else if (c->ConditionType == CONDITION_ACHIEVEMENT && !c->NegativeCondition)
                {
                    AchievementEntry const* a = sAchievementStore.LookupEntry(c->ConditionValue1);
                    if (!a)
                        continue;
                    if ((a->requiredFaction == 0 && player->GetTeamId(true) != TEAM_HORDE) || (a->requiredFaction == 1 && player->GetTeamId(true) != TEAM_ALLIANCE))
                        possible = false;
                    else
                        addTo(needs, { 'a', a->ID, std::string(DbcString(a->name)), 0, 0, player->HasAchieved(a->ID) });
                }
                else if (c->ConditionType == CONDITION_REPUTATION_RANK)
                {
                    uint32 const ranks = (c->NegativeCondition ? ~c->ConditionValue2 : c->ConditionValue2) & ALL_RANKS;
                    uint32 low = 0;
                    while (low < 8 && !(ranks & (1u << low)))
                        ++low;
                    if (low == 0 || low > 7)
                        continue;
                    int32 const have = player->GetReputationMgr().GetReputation(c->ConditionValue1);
                    addTo(needs, { 'r', c->ConditionValue1, FactionName(c->ConditionValue1), RANK_STARTS[low], have, have >= RANK_STARTS[low] });
                }
            }
            std::ptrdiff_t const left = std::count_if(needs.begin(), needs.end(), [](QuestNeed const& n) { return !n.met; });
            if (possible && (bestLeft < 0 || left < bestLeft))
            {
                best = std::move(needs);
                bestLeft = left;
            }
        }
        for (QuestNeed& need : best)
            addTo(out, std::move(need));
        return out;
    }
}
