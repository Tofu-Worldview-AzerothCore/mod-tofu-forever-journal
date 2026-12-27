/*
 * mod-forever-journal, Tofu Worldview fork: how the criteria of an achievement are shown (claude/cj/achievements.md, Criteria).
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_CRITERIA_H
#define MOD_JOURNAL_TOFU_CRITERIA_H

#include "Define.h"
#include <string>

struct AchievementCriteriaEntry;

namespace Journal::Criteria
{
    // Reads the criteria's own texts and conditions. At startup.
    void Load();

    // The name of a criterion that its data names wrongly or with a developer's note; "" for all others.
    std::string Label(uint32 criterion);

    // The criterion's text in Achievement_Criteria.dbc or achievement_criteria_dbc, which the core doesn't load; "" when it has none worth showing.
    std::string Text(uint32 criterion);

    // The same for a kill, only when it says what to do ("Kill Loken in 2 minutes or less"): the creature's name leaves that out.
    std::string KillText(uint32 criterion);

    std::string StandingName(uint32 amount);

    // The criterion as the player reads it: what to do, a colon, and to what ("Kill: Onyxia"). name: what it names; isText: that is a text (Label, Text, or an achievement's name) and not the name of a creature, item, quest, or place.
    std::string Sentence(AchievementCriteriaEntry const* c, std::string const& name, bool isText);

    // Whether what a criterion names is a placeholder nobody should read ("NPC Equip 23388").
    bool IsPlaceholder(std::string const& name);

    // A criterion the core never credits (table `disables`): it is not shown at all.
    bool IsOff(uint32 criterion);

    // One of several ways, with no source on this server: shown only to an account that has it.
    bool HasNoSource(uint32 criterion);

    // The spell an item teaches, 0 for none: an item and its spell are one thing in a list.
    uint32 TaughtBy(uint32 item);

    // The progression stage at which an achievement goes away for good, 0 for all that stay: only a Progression character before that stage can earn it.
    uint8 GoneAt(uint32 achievement);

    // Whether the other faction has the very same achievement (same name, criteria, and conditions, and not PvP or a challenge): the account view shows and counts the two as one.
    bool IsSame(uint32 achievement);
}

#endif
