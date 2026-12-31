/*
 * mod-forever-journal, Tofu Worldview fork: the Services & Settings page and the talent sets of the Talents page, server side. Addon side: addon/Journal/TofuServices.lua and TofuTalents.lua.
 *
 * The services themselves are mod-tofu-character-services' own (tofu_character_services_api.h, included behind __has_include): this file only carries its rows to the addon and the addon's buttons to it. Built without that module, SVCS answers 0 for available and the page says so. Every value is escaped (Journal::Escape), so an empty one arrives as "-".
 *
 *   SVCS:<req>                    -> SVCSR:<req>:<rows>:<available 0/1>, SVCSD rows <key>,<value>, SVCSE          the state of every service (keys: that header's Overview)
 *   SVCC:<req>                    -> SVCCR:<req>:<rows>, SVCCD rows, SVCCE    <guid>,<name>,<level>,<race>,<gender>,<class>,<shelved>,<being played>,<autonomous>
 *   SVCL:<req>                    -> SVCLR:<req>:<rows>, SVCLD rows, SVCLE    the account's deleted characters that can be restored: <guid>,<name>,<level>,<race>,<gender>,<class>,<seconds left, 0 forever>,<name taken>
 *   SVCB:<req>:<scope>            -> SVCBR:<req>:<rows>:<offered 0/1>:<load cost>:<reset cost>:<name of the equipped build>:<price of Dual Talent Specialization in copper, -1 not offered>:<its level>, SVCBD rows, SVCBE    talent builds of the character's class, scope c (its own sets), a (the account's), or s (everyone's): <owner guid>,<set, 0 what the owner uses right now>,<name>,<owner name>,<owner level>,<points>,<points>,<points>,<in use>,<may delete>
 *   SVCD:<req>:<owner guid>:<set> -> SVCDR:<req>:<rows>, SVCDD rows, SVCDE    one build: T,<talent>,<rank>, and for one of the character's own sets G,<slot 1 to 6>,<spell, 0 empty>
 *   SVCA:<req>                    -> SVCAR:<req>:<rows>, SVCAD rows, SVCAE    every autonomous alt on the realm: <name>,<level>,<class>,<in the world>
 *   SVCX:<req>:<action>[:<a>[:<b>]] -> SVCXR:<req>:0, SVCXE    runs a button (actions: that header's Act); its answer comes as a yellow line on screen and in chat, and the addon asks for the state again
 *
 * Released under the MIT License.
 */

#include "Journal.h"
#include "JournalTofu.h"
#include "JournalTofuServiceGoals.h"
#include "Player.h"
#include <string>
#include <string_view>
#include <vector>

#if __has_include("tofu_character_services_api.h")
#include "tofu_character_services_api.h"
#define TOFU_JOURNAL_HAS_SERVICES 1
#endif

namespace
{
    using namespace Journal;

    using Rows = std::vector<std::vector<std::string>>;

    void Answer(Player* player, std::string const& command, std::string const& req, Rows const& rows, std::string const& meta = "")
    {
        std::vector<std::string> lines;
        lines.reserve(rows.size());
        for (std::vector<std::string> const& row : rows)
        {
            std::string line;
            for (std::string const& value : row)
            {
                if (!line.empty())
                    line += ',';
                line += Escape(value);
            }
            lines.push_back(std::move(line));
        }
        Send(player, command + "R:" + req + ":" + std::to_string(lines.size()) + meta);
        SendRows(player, command + "D:" + req, lines);
        Send(player, command + "E:" + req);
    }

#ifdef TOFU_JOURNAL_HAS_SERVICES
    // What a button is about to change, or has changed; empty for a button with no achievement. The services answer in chat only, so an achievement goes by this being different afterwards.
    std::string StateFor(Player* player, std::string const& action, std::string const& a, std::string const& b)
    {
        if (action == "xppause" && a == "1")
            return player->HasPlayerFlag(PLAYER_FLAGS_NO_XP_GAIN) ? "paused" : "running";
        if (action == "xp")
        {
            for (TofuCharServices::Row const& row : TofuCharServices::Overview(player))
                if (row.size() > 1 && row[0] == "xp")
                    return "rate " + row[1];
        }
        else if (action == "swap")
        {
            std::string state = "shelf";
            for (TofuCharServices::Row const& row : TofuCharServices::Roster(player))
                if (row.size() > 6 && (row[0] == a || row[0] == b))
                    state += " " + row[0] + "=" + row[6];
            return state;
        }
        else if (action == "setload")
        {
            TofuCharServices::Row const talents = TofuCharServices::TalentState(player);
            return "equipped " + talents[3];
        }
        return "";
    }

    void Credit(Player* player, std::string const& action, std::string const& before, std::string const& a, std::string const& b)
    {
        if (before.empty() || StateFor(player, action, a, b) == before)
            return;
        ServiceGoals::Did(player, action == "xppause" ? ServiceGoals::PAUSED : action == "xp" ? ServiceGoals::RATE_CHANGED : action == "swap" ? ServiceGoals::SWAPPED : ServiceGoals::TALENTS_LOADED);
    }
#endif

    void HandleServices(Player* player, std::string_view command, std::string const& req, [[maybe_unused]] std::vector<std::string_view> const& args)
    {
#ifdef TOFU_JOURNAL_HAS_SERVICES
        auto field = [&args](std::size_t index) { return args.size() > index ? std::string(args[index]) : std::string(); };

        if (command == "SVCS")
        {
            Rows const rows = TofuCharServices::Overview(player);
            Answer(player, "SVCS", req, rows, rows.empty() ? ":0" : ":1");
        }
        else if (command == "SVCC")
            Answer(player, "SVCC", req, TofuCharServices::Roster(player));
        else if (command == "SVCL")
            Answer(player, "SVCL", req, TofuCharServices::DeletedCharacters(player));
        else if (command == "SVCB")
        {
            TofuCharServices::Row const talents = TofuCharServices::TalentState(player);
            Answer(player, "SVCB", req, TofuCharServices::TalentBuilds(player, field(2)), ":" + talents[0] + ":" + talents[1] + ":" + talents[2] + ":" + Escape(talents[3]) + ":" + talents[4] + ":" + talents[5]);
        }
        else if (command == "SVCD")
        {
            uint32 owner = 0, set = 0;
            ParseUInt(field(2), owner);
            ParseUInt(field(3), set);
            Answer(player, "SVCD", req, TofuCharServices::TalentBuild(player, owner, set));
        }
        else if (command == "SVCA")
            Answer(player, "SVCA", req, TofuCharServices::Realm(player));
        else if (command == "SVCX")
        {
            std::string const before = StateFor(player, field(2), field(3), field(4));
            if (TofuCharServices::Act(player, field(2), field(3), field(4)))
            {
                Credit(player, field(2), before, field(3), field(4));
                Answer(player, "SVCX", req, {});
            }
            else
                SendError(player, req, "unknown");
        }
        else
            SendError(player, req, "unknown");
#else
        if (command == "SVCS")
            Answer(player, "SVCS", req, {}, ":0");
        else
            SendError(player, req, "unavailable");
#endif
    }
}

// Called by AddJournalTofuServer (JournalTofuServer.cpp): both pages are the Server tab's.
void AddJournalTofuServices()
{
    Journal::RegisterCommand("SVC", HandleServices, 1.0f);
}
