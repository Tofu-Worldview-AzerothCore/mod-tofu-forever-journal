/*
 * mod-forever-journal, Tofu Worldview fork: a character in gear it isn't wearing, for the Try Gear page (JournalTofuStats.cpp).
 *
 * Dressing puts the numbers of other items on a real character for as long as it lives, with the core's own functions for putting items on and taking them off (Player::EquipItem and Player::RemoveItem, core 020e207), so that everything the core works out is right for the tried gear: stats, ratings, set bonuses, gems, enchants, and weapon talents. No item is moved, saved, bound, or shown to anyone, and nothing of the hooks and rules of a real change of gear runs. It must live and die inside one request: it never outlasts the function that made it. The world thread is the only one that runs then.
 *
 * Afterwards every number is compared with what it was. The core multiplies and divides percentages when auras come and go, so tiny differences are normal and are written back; a real one is logged and Broken() is true from then on, so that the page stops using this until the server restarts.
 *
 * Raid() adds the buffs of a full raid (JournalTofuRaidBuffs.h) in the same way, for the same length of time. While a character is dressed, no spell is shown to anyone (Quiet).
 *
 * What a real change does and this leaves out: moving the item in the inventory fields, its look, cooldowns and durations, achievements, quests, and OnPlayerEquip.
 *
 * Released under the MIT License.
 */

#ifndef JOURNAL_TOFU_DRESSING_H
#define JOURNAL_TOFU_DRESSING_H

#include "DBCStores.h"
#if __has_include("IndividualProgressionHaste.h")
#include "IndividualProgressionHaste.h"
#endif
#include "Item.h"
#include "JournalTofuRaidBuffs.h"
#include "Log.h"
#include "Player.h"
#include "SpellAuras.h"
#include "SpellInfo.h"
#include "SpellMgr.h"
#include <algorithm>
#include <array>
#include <bit>
#include <chrono>
#include <cmath>
#include <map>
#include <set>
#include <string>
#include <vector>

namespace Journal::Dressing
{
    using Set = std::array<Item*, EQUIPMENT_SLOT_END>;

    // The core keeps these to itself. A class made from Player may name the members, and the pointers to them work on any Player.
    struct Inside : Player
    {
        static constexpr std::size_t FLATS = TOTAL_VALUE + 1; // the flat numbers the core uses of each

        static Item*& WornAt(Player* player, uint8 slot) { return (player->*(&Inside::m_items))[slot]; }

        // Calls fn(<its first float>, <how many>) for every table of numbers that worn items change.
        template <typename Fn>
        static void Tables(Player* player, Fn&& fn)
        {
            // The core has room for a third number of each, which it never sets: it holds whatever was in memory.
            for (std::size_t mod = 0; mod < UNIT_MOD_END; ++mod)
                fn(&(player->*(&Inside::m_auraFlatModifiersGroup))[mod][0], FLATS);
            fn(&(player->*(&Inside::m_auraPctModifiersGroup))[0][0], std::size_t(UNIT_MOD_END) * MODIFIER_TYPE_PCT_END);
            fn(&(player->*(&Inside::m_weaponDamage))[0][0][0], std::size_t(MAX_ATTACK) * MAX_WEAPON_DAMAGE_RANGE * MAX_ITEM_PROTO_DAMAGES);
            fn(&(player->*(&Inside::m_auraBaseFlatMod))[0], std::size_t(BASEMOD_END));
            fn(&(player->*(&Inside::m_auraBasePctMod))[0], std::size_t(BASEMOD_END));
            fn(&player->m_modAttackSpeedPct[0], std::size_t(3));
        }
    };

    // Whether taking the tried gear off once left a character different.
    inline bool& Broken()
    {
        static bool broken = false;
        return broken;
    }

    // Whether a character is dressed now. Putting an item on casts its passive spells, and one with a visual would be seen each time: JournalTofuDressingServer (JournalTofuStats.cpp) sends none meanwhile.
    inline bool& Quiet()
    {
        static bool quiet = false;
        return quiet;
    }

    inline Set WornBy(Player* player)
    {
        Set set{};
        for (uint8 slot = EQUIPMENT_SLOT_START; slot < EQUIPMENT_SLOT_END; ++slot)
            set[slot] = player->GetItemByPos(INVENTORY_SLOT_BAG_0, slot);
        return set;
    }

    class Dressed
    {
    public:
        explicit Dressed(Player* player) : _player(player), _worn(WornBy(player)), _on(_worn), _health(player->GetHealth()), _ammo(player->GetUInt32Value(PLAYER_AMMO_ID))
        {
            Quiet() = true;
            Haste();
            for (Item* item : _worn)
                if (item)
                    _home[item] = { NULL_SLOT, nullptr }; // nowhere, while it is off
            for (uint8 i = 0; i < MAX_POWERS; ++i)
                _powers[i] = player->GetPower(Powers(i));
            auto const now = std::chrono::steady_clock::now();
            for (auto const& [id, aura] : player->GetOwnedAuras())
            {
                ++_auras[id];
                if (aura->IsProcOnCooldown(now))
                    _resting.insert({ id, aura->GetCastItemGUID() });
            }
            Read(_fields, _numbers);
            // The core leaves some numbers as they were when a weapon came off or a form changed, so they are worked out once before they are compared.
            Settle();
            Read(_settledFields, _settledNumbers);
        }

        Dressed(Dressed const&) = delete;
        Dressed& operator=(Dressed const&) = delete;

        ~Dressed()
        {
            for (auto const& [id, caster] : _raid)
                _player->RemoveOwnedAura(id, caster);
            Wear(_worn, _ammo);
            // Passives the character knows but did not have stay off.
            std::vector<uint32> extra;
            for (auto const& [id, aura] : _player->GetOwnedAuras())
                if (!_auras.contains(id) && aura->GetSpellInfo()->IsPassive() && !aura->GetCastItemGUID())
                    extra.push_back(id);
            for (uint32 id : extra)
                _player->RemoveOwnedAura(id, _player->GetGUID());
            // An effect that was put on again would be ready at once: it rests as long as after it went off.
            auto const now = std::chrono::steady_clock::now();
            for (auto const& [id, aura] : _player->GetOwnedAuras())
                if (_resting.contains({ id, aura->GetCastItemGUID() }) && !aura->IsProcOnCooldown(now))
                    if (SpellProcEntry const* proc = sSpellMgr->GetSpellProcEntry(id))
                        aura->AddProcCooldown(proc, now);
            // A smaller maximum cut them.
            if (_player->GetHealth() != _health)
                _player->SetHealth(_health);
            for (uint8 i = 0; i < MAX_POWERS; ++i)
                if (_player->GetPower(Powers(i)) != _powers[i])
                    _player->SetPower(Powers(i), _powers[i]);
            Check();
            Quiet() = false;
        }

        // Puts every raid buff on that the character doesn't have, until this ends. One that would not add up with what is there stays off, so nothing real is replaced.
        void Raid()
        {
            RaidBuffs::Each(_player, [this](SpellInfo const* spell, uint8 effects, ObjectGuid caster)
            {
                // By hand and not with Unit::AddAura, which would give an aura of a paladin or a totem to the whole group.
                Aura* aura = Aura::TryCreate(spell, effects, _player, nullptr, nullptr, nullptr, caster);
                if (!aura)
                    return;
                _raid.emplace_back(spell->Id, caster);
                if (AuraApplication* application = _player->_CreateAuraApplication(aura, aura->GetEffectMask()))
                    _player->_ApplyAura(application, aura->GetEffectMask());
            });
            Settle();
        }

        Set const& Worn() const { return _worn; }
        Set const& On() const { return _on; }

        // Changes into set. ammo: the item the ranged weapon shoots.
        void Wear(Set const& set, uint32 ammo)
        {
            if (set == _on && ammo == _player->GetUInt32Value(PLAYER_AMMO_ID))
                return;
            _player->SetCanModifyStats(false);
            for (uint8 slot = EQUIPMENT_SLOT_START; slot < EQUIPMENT_SLOT_END; ++slot)
                if (_on[slot] && _on[slot] != set[slot])
                    TakeOff(slot);
            for (uint8 slot = EQUIPMENT_SLOT_START; slot < EQUIPMENT_SLOT_END; ++slot)
                if (set[slot] && _on[slot] != set[slot])
                    PutOn(slot, set[slot]);
            // Without ammunition _ApplyAmmoBonuses would keep the damage of the last.
            _player->RemoveAmmo();
            if (ammo)
            {
                _player->SetUInt32Value(PLAYER_AMMO_ID, ammo);
                _player->_ApplyAmmoBonuses();
            }
            WeaponTalents();
            Haste();
            _player->SetCanModifyStats(true);
            Settle();
        }

    private:
        struct Place { uint8 slot; Bag* bag; };

        // Works out everything that depends on the gear that is on.
        void Settle()
        {
            _player->UpdateAllStats();
            for (WeaponAttackType type : { BASE_ATTACK, OFF_ATTACK, RANGED_ATTACK })
                _player->UpdateWeaponDependentAuras(type);
            _player->UpdateAttackPowerAndDamage(false);
            _player->UpdateAttackPowerAndDamage(true);
            for (WeaponAttackType type : { BASE_ATTACK, OFF_ATTACK, RANGED_ATTACK })
                _player->UpdateDamagePhysical(type);
            _player->UpdateTitansGrip();
        }

        void Read(std::vector<uint32>& fields, std::vector<float>& numbers)
        {
            for (uint32 i = 0; i < _player->GetValuesCount(); ++i)
                fields.push_back(_player->GetUInt32Value(uint16(i)));
            Inside::Tables(_player, [&numbers](float* first, std::size_t count) { numbers.insert(numbers.end(), first, first + count); });
        }

        void Mods(Item* item, uint8 slot, bool apply)
        {
            // As Player::_ApplyItemMods, without the clocks of temporary enchants and the spells that need a certain weapon (WeaponTalents).
            if (item->IsBroken())
                return;
            if (item->HasSocket())
                _player->CorrectMetaGemEnchants(slot, apply);
            _player->_ApplyItemBonuses(item->GetTemplate(), slot, apply);
            // Only what works while it is worn: the core also ends the effects of using an item when it comes off (Player::ApplyItemEquipSpell).
            for (auto const& effect : item->GetTemplate()->Spells)
                if (effect.SpellId && effect.SpellTrigger == ITEM_SPELLTRIGGER_ON_EQUIP)
                    if (SpellInfo const* spell = sSpellMgr->GetSpellInfo(effect.SpellId))
                        _player->ApplyEquipSpell(spell, item, apply);
            uint16 const look = PLAYER_VISIBLE_ITEM_1_ENCHANTMENT + slot * 2;
            uint32 const shown = _player->GetUInt32Value(look);
            for (uint8 i = 0; i < MAX_ENCHANTMENT_SLOT; ++i)
                _player->ApplyEnchantment(item, EnchantmentSlot(i), apply, false);
            _player->SetUInt32Value(look, shown);
        }

        void TakeOff(uint8 slot)
        {
            Item* item = _on[slot];
            if (item->GetTemplate()->ItemSet)
                RemoveItemsSetItem(_player, item->GetTemplate());
            Mods(item, slot, false);
            Inside::WornAt(_player, slot) = nullptr;
            _on[slot] = nullptr;
            Place const home = _home[item];
            item->SetSlot(home.slot);
            item->SetContainer(home.bag);
        }

        void PutOn(uint8 slot, Item* item)
        {
            if (!_home.contains(item))
                _home[item] = { item->GetSlot(), item->GetContainer() };
            item->SetSlot(slot);
            item->SetContainer(nullptr);
            Inside::WornAt(_player, slot) = item;
            _on[slot] = item;
            if (item->GetTemplate()->ItemSet)
                AddItemsSetItem(_player, item);
            Mods(item, slot, true);
        }

        // A hunter's haste from the quiver or built into the shots goes by the ranged weapon and the progression stage. Bags are not tried, so a real change of weapon leaves this to the progression module, and so does this.
        void Haste()
        {
#if __has_include("IndividualProgressionHaste.h")
            RangedHaste::Refresh(_player);
#endif
        }

        // Talents and passives that need a certain weapon or armor. Buffs that need one stay, so that no real buff is lost.
        void WeaponTalents()
        {
            std::vector<uint32> gone;
            for (auto const& [id, aura] : _player->GetOwnedAuras())
            {
                SpellInfo const* spell = aura->GetSpellInfo();
                if (spell->IsPassive() && spell->EquippedItemClass >= 0 && !aura->GetCastItemGUID() && aura->GetCasterGUID() == _player->GetGUID() && !_player->HasItemFitToSpellRequirements(spell))
                    gone.push_back(id);
            }
            for (uint32 id : gone)
            {
                _player->RemoveOwnedAura(id, _player->GetGUID());
                _dropped.insert(id);
            }
            _player->ApplyItemDependentAuras(nullptr, true);
            // That gives back only what the character has learned. One that a module put on comes back here, as soon as a weapon fits it again.
            for (uint32 id : _dropped)
                if (SpellInfo const* spell = sSpellMgr->GetSpellInfo(id); spell && !_player->HasAura(id) && _player->HasItemFitToSpellRequirements(spell))
                    _player->AddAura(id, _player);
        }

        static bool Near(float a, float b)
        {
            // What is not a number never equals itself.
            if (std::bit_cast<uint32>(a) == std::bit_cast<uint32>(b) || (std::isnan(a) && std::isnan(b)))
                return true;
            return std::fabs(a - b) <= std::max(0.05f, std::max(std::fabs(a), std::fabs(b)) * 0.001f);
        }

        // A field is a whole number or a decimal one, and only the core knows which.
        static bool SameField(uint32 was, uint32 is)
        {
            if (std::abs(int64(int32(was)) - int64(int32(is))) <= 2)
                return true;
            float const a = std::bit_cast<float>(was), b = std::bit_cast<float>(is);
            auto decimal = [](float v) { return v == 0.0f || (std::isfinite(v) && std::fabs(v) > 1e-6f && std::fabs(v) < 1e9f); };
            return decimal(a) && decimal(b) && Near(a, b);
        }

        bool HasWeapon(uint8 attack) const
        {
            Item const* item = _worn[EQUIPMENT_SLOT_MAINHAND + attack];
            return item && item->GetTemplate()->Class == ITEM_CLASS_WEAPON;
        }

        // The numbers of a hand without a weapon are left over from whatever was in it last.
        bool LeftOver(uint32 field) const
        {
            return (!HasWeapon(OFF_ATTACK) && (field == UNIT_FIELD_MINOFFHANDDAMAGE || field == UNIT_FIELD_MAXOFFHANDDAMAGE || field == PLAYER_OFFHAND_CRIT_PERCENTAGE || field == PLAYER_OFFHAND_EXPERTISE)) || (!HasWeapon(RANGED_ATTACK) && (field == UNIT_FIELD_MINRANGEDDAMAGE || field == UNIT_FIELD_MAXRANGEDDAMAGE || field == PLAYER_RANGED_CRIT_PERCENTAGE)) || field == UNIT_FIELD_AURASTATE;
        }

        // Compares the character with what it was and puts the exact numbers back.
        void Check()
        {
            // A buff can go for good with the item it came from, and an effect that had been dispelled can come back. Then the numbers just worked out are the right ones and stay.
            std::map<uint32, uint32> auras;
            for (auto const& [id, aura] : _player->GetOwnedAuras())
                ++auras[id];
            if (auras != _auras)
            {
                std::string changed;
                for (auto const& [id, count] : _auras)
                    if (!auras.contains(id) || auras[id] < count)
                        changed += " -" + std::to_string(id);
                for (auto const& [id, count] : auras)
                    if (!_auras.contains(id) || _auras[id] < count)
                        changed += " +" + std::to_string(id);
                LOG_WARN("module", "Journal: Try Gear changed the auras of {}:{}", _player->GetName(), changed);
                return;
            }

            std::string wrong;
            std::size_t const weapons = std::size_t(UNIT_MOD_END) * (Inside::FLATS + std::size_t(MODIFIER_TYPE_PCT_END)), each = std::size_t(MAX_WEAPON_DAMAGE_RANGE) * MAX_ITEM_PROTO_DAMAGES;
            std::size_t at = 0;
            Inside::Tables(_player, [&](float* first, std::size_t count)
            {
                for (std::size_t i = 0; i < count; ++i, ++at)
                {
                    bool const bare = at >= weapons && at < weapons + MAX_ATTACK * each && !HasWeapon(uint8((at - weapons) / each));
                    if (!bare && !Near(first[i], _numbers[at]) && !Near(first[i], _settledNumbers[at]))
                        wrong += " number " + std::to_string(at) + " " + std::to_string(_settledNumbers[at]) + " -> " + std::to_string(first[i]);
                    first[i] = _numbers[at];
                }
            });
            for (uint32 i = 0; i < _fields.size(); ++i)
            {
                uint32 const is = _player->GetUInt32Value(uint16(i));
                if (!SameField(_fields[i], is) && !SameField(_settledFields[i], is) && !LeftOver(i))
                    wrong += " field " + std::to_string(i) + " " + std::to_string(_settledFields[i]) + " -> " + std::to_string(is);
                if (is != _fields[i])
                    _player->SetUInt32Value(uint16(i), _fields[i]);
            }
            if (WornBy(_player) != _worn)
                wrong += " worn items";
            if (wrong.empty())
                return;
            Broken() = true;
            LOG_ERROR("module", "Journal: Try Gear left {} different and is off until the server restarts:{}", _player->GetName(), wrong);
        }

        Player* _player;
        Set const _worn;
        Set _on;
        std::map<Item*, Place> _home;
        uint32 const _health;
        uint32 const _ammo;
        std::array<uint32, MAX_POWERS> _powers{};
        std::vector<uint32> _fields, _settledFields;
        std::vector<float> _numbers, _settledNumbers;
        std::set<std::pair<uint32, ObjectGuid>> _resting; // spells with an effect that went off a moment ago, and their items
        std::map<uint32, uint32> _auras; // how many of each spell
        std::set<uint32> _dropped; // passives that went with a weapon
        std::vector<std::pair<uint32, ObjectGuid>> _raid; // the raid buffs put on, each with its made-up caster
    };
}

#endif
