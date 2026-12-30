/*
 * mod-forever-journal, Tofu Worldview fork: the figures of the account's characters on My Characters (Services & Settings; addon side: TofuServices.lua): achievement points, average item level, and GearScore.
 *
 *   CHF:<req> -> CHFR:<req>:<rows>, CHFD rows, CHFE
 *       <guid>,<achievement points>,<average item level x10>,<GearScore>
 *
 * Everything is as of each character's last save; for the one being played the addon asks the client, which knows better. A character with no achievement and nothing worn has no row. The points are of what the character earned itself, as its own achievement window counts them.
 *
 * Released under the MIT License.
 */

#include "DatabaseEnv.h"
#include "DBCStores.h"
#include "Journal.h"
#include "JournalTofu.h"
#include "JournalTofuGearScoreRules.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "QueryResult.h"
#include "StringFormat.h"
#include "WorldSession.h"
#include <cmath>
#include <map>
#include <memory>
#include <string>
#include <vector>

namespace
{
    using namespace Journal;

    struct Figures
    {
        uint32 points = 0;
        bool hunter = false;
        std::vector<GearScore::Worn> worn;
    };

    void HandleFigures(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& /*args*/)
    {
        if (command != "CHF")
        {
            SendError(player, req, "unknown");
            return;
        }

        WorldSession* session = player->GetSession();
        ObjectGuid const asked = player->GetGUID();
        uint32 const account = session->GetAccountId();
        auto figures = std::make_shared<std::map<uint32, Figures>>();
        auto current = [session, asked]() -> Player*
        {
            Player* viewer = session->GetPlayer();
            return viewer && viewer->GetGUID() == asked && viewer->IsInWorld() ? viewer : nullptr;
        };

        // The first number of `enchantments` is the permanent enchant.
        session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(Acore::StringFormat(
            "SELECT CAST(c.`guid` AS UNSIGNED), CAST(c.`class` AS UNSIGNED), CAST(ci.`slot` AS UNSIGNED), CAST(ii.`itemEntry` AS UNSIGNED), CAST(SUBSTRING_INDEX(COALESCE(ii.`enchantments`, '0'), ' ', 1) AS UNSIGNED) FROM `characters` c "
            "JOIN `character_inventory` ci ON ci.`guid` = c.`guid` AND ci.`bag` = 0 AND ci.`slot` < {} JOIN `item_instance` ii ON ii.`guid` = ci.`item` "
            "WHERE c.`account` = {} AND c.`deleteInfos_Name` IS NULL", uint32(EQUIPMENT_SLOT_END), account))
            .WithChainingCallback([figures, current, account](QueryCallback& next, QueryResult result)
            {
                if (!current())
                    return;
                if (result)
                    do
                    {
                        Field* f = result->Fetch();
                        ItemTemplate const* proto = sObjectMgr->GetItemTemplate(uint32(f[3].Get<uint64>()));
                        if (!proto)
                            continue;
                        Figures& of = (*figures)[uint32(f[0].Get<uint64>())];
                        of.hunter = f[1].Get<uint64>() == CLASS_HUNTER;
                        of.worn.push_back({ uint32(f[2].Get<uint64>()), proto->InventoryType, proto->Quality, proto->ItemLevel, f[4].Get<uint64>() != 0 });
                    } while (result->NextRow());
                next.SetNextQuery(CharacterDatabase.AsyncQuery(Acore::StringFormat(
                    "SELECT CAST(a.`guid` AS UNSIGNED), CAST(a.`achievement` AS UNSIGNED) FROM `characters` c JOIN `character_achievement` a ON a.`guid` = c.`guid` "
                    "WHERE c.`account` = {} AND c.`deleteInfos_Name` IS NULL", account)));
            })
            .WithCallback([figures, current, req](QueryResult result)
            {
                Player* viewer = current();
                if (!viewer)
                    return;
                if (result)
                    do
                    {
                        Field* f = result->Fetch();
                        if (AchievementEntry const* achievement = sAchievementStore.LookupEntry(uint32(f[1].Get<uint64>())))
                            (*figures)[uint32(f[0].Get<uint64>())].points += achievement->points;
                    } while (result->NextRow());

                std::vector<std::string> rows;
                for (auto const& [guid, of] : *figures)
                {
                    GearScore::Result const gear = GearScore::Of(of.worn, of.hunter);
                    rows.push_back(Acore::StringFormat("{},{},{},{}", guid, of.points, uint32(std::lround(gear.level * 10)), gear.score));
                }
                Send(viewer, "CHFR:" + req + ":" + std::to_string(rows.size()));
                SendRows(viewer, "CHFD:" + req, rows);
                Send(viewer, "CHFE:" + req);
            }));
    }
}

// Called by AddJournalTofuServer (JournalTofuServer.cpp), like the page's other half.
void AddJournalTofuFigures()
{
    Journal::RegisterCommand("CHF", HandleFigures, 2.0f);
}
