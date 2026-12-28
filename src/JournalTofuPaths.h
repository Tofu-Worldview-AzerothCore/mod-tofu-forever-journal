/*
 * mod-forever-journal, Tofu Worldview fork: Path of the <class> and the achievement for all ten (JournalTofuPaths.cpp). The IDs, the specializations, and which deed counts for which one; only the core's basic headers, so tools/goals_test.cpp can check it.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_PATHS_H
#define MOD_JOURNAL_TOFU_PATHS_H

#include "Define.h"
#include <array>
#include <functional>
#include <string>
#include <unordered_map>

class Player;

namespace Journal::Paths
{
    // mod-retail-achievements' "Path of the Warrior" to "Path of the Warlock", in the order of the class IDs 1 to 9, and the server's own for druids. The internal repo's tools/tofu-achievements/ holds their texts and criteria.
    constexpr uint32 FIRST = 9320;
    constexpr uint32 LAST = 9328;
    constexpr uint32 DRUID = 60594;
    // Every one of the ten, on whatever characters of the account; its title is mod-realm-first-titles' (85, the Supreme).
    constexpr uint32 ALL = 60595;

    constexpr uint8 CLASS_COUNT = 10;
    constexpr uint8 CLASSES[CLASS_COUNT] = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 11 };
    constexpr uint8 CLASS_ID_DRUID = 11;

    constexpr uint8 LEVEL = 80;
    constexpr uint32 LICH_KING = 36597;         // in every size and difficulty
    constexpr uint32 LICH_KING_MAP = 631;
    constexpr uint32 ARENA_RATING = 1750;       // the personal rating a rated arena win has to leave the character with. The texts in the internal repo name it: change both together

    // The Path of a class, or 0.
    constexpr uint32 Of(uint8 classId)
    {
        return classId >= 1 && classId <= 9 ? FIRST + classId - 1 : classId == CLASS_ID_DRUID ? DRUID : 0;
    }

    constexpr bool Is(uint32 achievement)
    {
        return (achievement >= FIRST && achievement <= LAST) || achievement == DRUID;
    }

    // What Sync never copies: a Path is one character's own, and every character of the account gets the one for all ten by itself.
    constexpr bool IsPersonal(uint32 achievement)
    {
        return Is(achievement) || achievement == ALL;
    }

    // ---- deeds and specializations ----

    enum Deed : uint8 { DEED_LEVEL = 0, DEED_LICH_KING, DEED_ARENA, DEED_LICH_KING_AGAIN, MAX_DEEDS };  // the last one for druids only, who have a fourth specialization
    constexpr uint8 DeedsOf(uint8 classId) { return classId == CLASS_ID_DRUID ? 4 : 3; }

    // A class's specializations: 0 to 2 are its talent trees in the client's order. A druid's are Balance, Feral as a cat, Feral as a bear, and Restoration.
    constexpr uint8 NO_SPEC = 255;
    constexpr uint8 SPEC_CAT = 1;
    constexpr uint8 SPEC_BEAR = 2;
    constexpr uint8 SPEC_RESTORATION = 3;

    // The criterion of a deed: 60250 to 60276 for classes 1 to 9, three each, and 60277 to 60280 for druids. 0 where there is none.
    constexpr uint32 FIRST_CRITERION = 60250;
    constexpr uint32 Criterion(uint8 classId, uint8 deed)
    {
        if (!Of(classId) || deed >= DeedsOf(classId))
            return 0;
        return FIRST_CRITERION + (classId == CLASS_ID_DRUID ? 27 : (classId - 1) * 3) + deed;
    }

    // The criterion of ALL for a class: 60281 to 60290. 0 for no class.
    constexpr uint32 FIRST_ALL_CRITERION = 60281;
    constexpr uint32 AllCriterion(uint8 classId)
    {
        return !Of(classId) ? 0 : FIRST_ALL_CRITERION + (classId == CLASS_ID_DRUID ? 9 : classId - 1);
    }

    // For each deed, the specializations it was done in, one bit each.
    using Masks = std::array<uint8, MAX_DEEDS>;

    // The specialization each deed counts for when each needs one of its own, NO_SPEC for a deed that doesn't count: as many count as can. A deed that counted before (done) always goes on counting, so a criterion once full never empties.
    constexpr std::array<uint8, MAX_DEEDS> Assigned(Masks const& masks, std::array<bool, MAX_DEEDS> const& done)
    {
        std::array<uint8, 8> owner{};           // the deed + 1 that holds a specialization
        auto place = [&](auto&& self, uint8 deed, uint8& tried) -> bool
        {
            for (uint8 spec = 0; spec < 8; ++spec)
            {
                if (!(masks[deed] & (1 << spec)) || (tried & (1 << spec)))
                    continue;
                tried |= uint8(1 << spec);
                if (!owner[spec] || self(self, owner[spec] - 1, tried))
                {
                    owner[spec] = deed + 1;
                    return true;
                }
            }
            return false;
        };
        for (bool before : { true, false })
            for (uint8 deed = 0; deed < MAX_DEEDS; ++deed)
                if (done[deed] == before)
                {
                    uint8 tried = 0;
                    place(place, deed, tried);
                }
        std::array<uint8, MAX_DEEDS> specs{};
        specs.fill(NO_SPEC);
        for (uint8 spec = 0; spec < 8; ++spec)
            if (owner[spec])
                specs[owner[spec] - 1] = spec;
        return specs;
    }

    // Which deeds count.
    constexpr std::array<bool, MAX_DEEDS> Counted(Masks const& masks, std::array<bool, MAX_DEEDS> const& done)
    {
        std::array<uint8, MAX_DEEDS> const specs = Assigned(masks, done);
        std::array<bool, MAX_DEEDS> counted{};
        for (uint8 deed = 0; deed < MAX_DEEDS; ++deed)
            counted[deed] = specs[deed] != NO_SPEC;
        return counted;
    }

    // The specializations a deed was done in besides those that count for it. A druid's two Lich King deeds are the same kills, so what counts for one is not listed at the other.
    constexpr uint8 Others(Masks const& masks, std::array<uint8, MAX_DEEDS> const& specs, uint8 deed)
    {
        uint8 rest = masks[deed];
        auto drop = [&](uint8 of) { if (specs[of] != NO_SPEC) rest &= uint8(~(1u << specs[of])); };
        drop(deed);
        if (deed == DEED_LICH_KING)
            drop(DEED_LICH_KING_AGAIN);
        else if (deed == DEED_LICH_KING_AGAIN)
            drop(DEED_LICH_KING);
        return deed == DEED_LICH_KING_AGAIN && specs[DEED_LICH_KING] == NO_SPEC ? uint8(0) : rest;
    }

    // The viewer's own Path while it is still at it, or 0.
    uint32 OpenPath(Player* player);

    // The names of specializations given as bits, joined with +; - for none.
    std::string SpecNames(uint8 classId, uint8 mask);

    // What each character of the viewer's account did its deeds in, by guid, read from the saved player settings (the viewer's live ones). Calls back on the viewer's session, never without the viewer.
    void LoadMasks(Player* viewer, std::function<void(Player*, std::unordered_map<uint32, Masks> const&)> callback);
}

// Registers the rules; the loader calls it.
void AddJournalTofuPaths();

#endif
