/*
 * mod-forever-journal, Tofu Worldview fork: the PvP tab's lists of people: every vendor that takes honor or arena points, and every Arena Organizer (JournalTofuPvpSpend.cpp).
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_PVP_SPEND_H
#define MOD_JOURNAL_TOFU_PVP_SPEND_H

#include "Define.h"
#include <string>
#include <string_view>
#include <vector>

class Player;

namespace Journal::PvpSpend
{
    // Who holds Halaa: 1 the Alliance, 2 the Horde, 0 nobody (JournalTofuPvp.cpp).
    uint8 HalaaHolder();
    // PVPV:<req>:<H honor | P arena points | O Arena Organizers>[:<vendor>[:<zone name>]]: the ones the character can deal with, or with a vendor where it stands and a flag on the map.
    void Handle(Player* player, std::string const& req, std::vector<std::string_view> const& args);
}

#endif
