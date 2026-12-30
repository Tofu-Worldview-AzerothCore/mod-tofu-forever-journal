// Tofu Worldview fork: what ends a quest for a character besides a progression stage and a level, and what it asks for before it can be taken. Read from the quest's own data and its conditions (quest_template_addon, and conditions of source type 19), so no quest is named here. Used by JournalQuests.cpp for the V row's bits and the QSTI answer (its header).
#ifndef MOD_FOREVER_JOURNAL_TOFU_QUEST_ENDS_H
#define MOD_FOREVER_JOURNAL_TOFU_QUEST_ENDS_H

#include "Define.h"
#include <functional>
#include <string>
#include <vector>

class Player;
class Quest;

namespace Journal::Quests
{
    // kind: Q turning in the quest id, T taking it (a breadcrumb's own quest), R standing with the faction id at or over value.
    struct QuestEnd
    {
        char kind;
        uint32 id;
        int32 value;
        bool operator==(QuestEnd const&) const = default;
    };

    // Each of these ends the quest by itself. For Build: the conditions have to be loaded.
    std::vector<QuestEnd> FindEnds(Quest const* q);
    bool IsOver(Player* player, QuestEnd const& end);
    // Where the player stands with it: 0 not taken, 1 in the log, 2 turned in; for R the reputation.
    int32 HaveOf(Player* player, QuestEnd const& end);

    // kind: q a quest turned in, l one in the log, r value reputation with a faction, s value points of a skill, a an achievement.
    struct QuestNeed
    {
        char kind;
        uint32 id;
        std::string name;
        int32 value;
        int32 have;
        bool met;
    };

    // What the quest asks for, of several ways the one the player is nearest to. mine: whether the player can do a quest.
    std::vector<QuestNeed> FindNeeds(Player* player, Quest const* q, std::function<bool(Quest const*)> const& mine);
}

#endif
