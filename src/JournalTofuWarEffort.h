/*
 * mod-forever-journal, Tofu Worldview fork: the PvP achievements that all of an account's characters of one faction work on together (Chris, 2026-12-27: PvP is the faction's war). Every other achievement is done by one character, but for the few no character could finish alone (IsSharedWork, JournalTofuAchievements.cpp).
 *
 * Which: an achievement of the PvP pages whose criteria are deeds that add up, more than one of them (WarEffortRules::Pools), and of the server's own those of Goals::IsWarSum and Goals::IsWarRecord. Never a feat of one battle, a streak, a rating, a reputation, or a thing owned.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_WAR_EFFORT_H
#define MOD_JOURNAL_TOFU_WAR_EFFORT_H

#include "Define.h"
#include "JournalTofuWarEffortRules.h"
#include <array>
#include <unordered_map>
#include <unordered_set>

class Player;
struct AchievementEntry;

namespace Journal::WarEffort
{
    // The kills whose victims count once however many characters killed them, or that are counted for each victim. One character's, or a side's added up.
    struct Record
    {
        std::unordered_map<uint32, uint32> killsOf;   // bounty target: how often killed
        std::unordered_set<uint32> targets;           // bounty targets killed, by Goals::TargetKey
        std::unordered_set<uint32> bigger;            // players at least BIGGER_LEVELS above, killed at level 19 or lower

        void Add(Record const& other);
    };

    // The viewer's own part, then the account's Alliance and Horde characters: the first three of Progress::Rules' sides.
    enum : uint8 { OWN, ALLIANCE, HORDE, SIDES };
    struct Table
    {
        bool ready = false;   // false until the account was first looked at, some seconds after a login
        std::unordered_map<uint32, std::array<uint64, SIDES>> criteria;
    };

    // Any thread, after startup.
    bool Is(uint32 achievement);

    // The numbers of the viewer's account as last looked at, at most a few seconds old. Any thread.
    Table TableOf(Player* viewer);
    Rules::State StateOf(AchievementEntry const* ach, Table const& table, uint8 side);

    // Something was recorded that raises no criterion of the character itself. Any thread.
    void Changed(Player* player);
}

// After AddJournalTofuGoals: at a login the character's records are read first.
void AddJournalTofuWarEffort();

#endif
