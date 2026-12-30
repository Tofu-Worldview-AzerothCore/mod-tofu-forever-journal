/*
 * mod-forever-journal, Tofu Worldview fork: the places of the world that lead to instances. Written by tools/build_map_model.py; do not edit.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_OUTSIDE_H
#define MOD_JOURNAL_TOFU_OUTSIDE_H

#include <cstdint>
#include <vector>

namespace Journal::Places
{
    // round: over 0 for a round box, its radius around the middle.
    struct OutsideBox
    {
        float x0, x1, y0, y1, z0, z1, round;

        bool Holds(float x, float y, float z) const
        {
            if (x < x0 || x > x1 || y < y0 || y > y1 || z < z0 || z > z1)
                return false;
            float const a = x - (x0 + x1) / 2.0f, b = y - (y0 + y1) / 2.0f;
            return round <= 0.0f || a * a + b * b <= round * round;
        }
    };

    struct Outside
    {
        uint32_t id;                        // as in the addon's INSTANCE_MODELS
        uint32_t map;                       // of the world
        std::vector<OutsideBox> boxes;
        std::vector<uint32_t> instances;    // the maps of the instances
    };

    inline std::vector<Outside> const OUTSIDE = {
        { 10001, 0, { { -7710.0f, -7345.0f, -1400.0f, -1000.0f, 205.0f, 330.0f, 0.0f }, { -7960.0f, -7700.0f, -1170.0f, -1060.0f, 180.0f, 235.0f, 0.0f }, { -7720.0f, -7165.0f, -1240.0f, -870.0f, 100.0f, 215.0f, 0.0f } }, { 229, 230, 409, 469 } }, // Blackrock Mountain
        { 10002, 1, { { -860.0f, -500.0f, -2420.0f, -1950.0f, -60.0f, 72.0f, 0.0f }, { -835.0f, -785.0f, -2065.0f, -2015.0f, 92.0f, 112.0f, 0.0f } }, { 43 } }, // Wailing Caverns
        { 10003, 1, { { 4060.0f, 4440.0f, 640.0f, 1010.0f, -60.0f, -2.5f, 0.0f } }, { 48 } }, // Blackfathom Deeps
        { 10004, 0, { { -6310.0f, -6045.0f, -3245.0f, -2850.0f, 170.0f, 275.0f, 0.0f } }, { 70 } }, // Uldaman
        { 10005, 0, { { -5130.0f, -4800.0f, 620.0f, 1000.0f, 180.0f, 291.0f, 0.0f }, { -5220.0f, -5130.0f, 610.0f, 1000.0f, 180.0f, 291.0f, 0.0f }, { -5200.0f, -5150.0f, 565.0f, 725.0f, 291.0f, 403.0f, 0.0f } }, { 90 } }, // Gnomeregan
        { 10006, 0, { { -10540.0f, -10130.0f, -4110.0f, -3720.0f, -200.0f, -2.0f, 0.0f }, { -10520.0f, -10370.0f, -3905.0f, -3760.0f, 21.0f, 60.0f, 0.0f } }, { 109 } }, // Sunken Temple
        { 10007, 0, { { 2825.0f, 2945.0f, -875.0f, -705.0f, 157.5f, 180.0f, 0.0f }, { 2885.0f, 3000.0f, -785.0f, -690.0f, 140.0f, 158.0f, 0.0f } }, { 189 } }, // Scarlet Monastery
        { 10008, 0, { { -11360.0f, -11070.0f, 1440.0f, 1700.0f, 0.0f, 38.0f, 0.0f } }, { 36 } }, // The Deadmines
        { 10009, 1, { { -4330.0f, -3480.0f, 690.0f, 1345.0f, 118.0f, 200.0f, 0.0f }, { -4110.0f, -3960.0f, 60.0f, 200.0f, 0.0f, 45.0f, 0.0f }, { -4140.0f, -4065.0f, 55.0f, 130.0f, 70.0f, 80.0f, 0.0f } }, { 429 } }, // Dire Maul
        { 10010, 1, { { -1600.0f, -1120.0f, 2560.0f, 3070.0f, 40.0f, 101.0f, 0.0f }, { -1500.0f, -1395.0f, 2900.0f, 3060.0f, 95.0f, 140.0f, 0.0f } }, { 349 } }, // Maraudon
        { 10011, 1, { { -8900.0f, -8150.0f, -4560.0f, -3930.0f, -260.0f, -185.0f, 0.0f }, { -8230.0f, -8080.0f, -4240.0f, -4100.0f, -190.0f, -140.0f, 0.0f }, { -8540.0f, -8070.0f, -4725.0f, -4560.0f, -215.0f, -95.0f, 0.0f }, { -8200.0f, -8060.0f, -4930.0f, -4720.0f, -115.0f, 38.0f, 0.0f } }, { 269, 534, 560, 595 } }, // Caverns of Time
        { 10012, 530, { { -435.0f, -185.0f, 2990.0f, 3240.0f, -55.0f, 80.0f, 125.0f }, { -365.0f, -265.0f, 3020.0f, 3135.0f, -140.0f, -85.0f, 0.0f } }, { 540, 542, 543, 544 } }, // Hellfire Citadel
        { 10013, 530, { { 590.0f, 950.0f, 6620.0f, 7100.0f, -140.0f, -58.0f, 0.0f } }, { 545, 546, 547, 548 } }, // Coilfang Reservoir
        { 10014, 530, { { -3690.0f, -3030.0f, 4613.0f, 5273.0f, -125.0f, -20.0f, 330.0f } }, { 555, 556, 557, 558 } }, // Auchindoun
        { 10015, 0, { { -11200.0f, -10965.0f, -2110.0f, -1850.0f, 25.0f, 130.0f, 0.0f } }, { 532 } }, // Karazhan
    };
}

#endif
