#!/usr/bin/env python3
"""What tools/extract_script_fights.py reads in a boss script. Run: python3 tools/script_fights_test.py. Expected: script fights test OK."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import extract_script_fights as fights  # noqa: E402

CONSTS = {"SPELL_A": 1, "SPELL_B": 2, "SPELL_C": 3, "SPELL_D": 4, "SPELL_E": 5, "SPELL_F": 6, "SPELL_G": 7, "SPELL_H": 8, "SPELL_I": 9, "SPELL_J": 10}
BODY = """{
    void Reset() override
    {
        ScheduleHealthCheckEvent({ 75, 50 }, [&] { DoCastSelf(SPELL_D); });
        ScheduleHealthCheckEvent(25, [&] { Talk(SAY_LOW); });
    }
    void JustEngagedWith(Unit* who) override
    {
        events.ScheduleEvent(EVENT_A, 5s, 10s);
        events.ScheduleEvent(EVENT_B, 3s + delay);
        if (IsHeroic())
            events.ScheduleEvent(EVENT_G, 7s);
        events.ScheduleEvent(EVENT_HEAL, 7s);
        scheduler.Schedule(6s, [this](TaskContext context)
        {
            DoCastVictim(SPELL_C);
            context.Repeat(7s, 11s);
        }).Schedule(4s, 8s, [this](TaskContext context)
        {
            if (roll_chance_i(50))
                DoCastVictim(SPELL_E);
            context.Repeat();
        }).Schedule(20s, [this](TaskContext context)
        {
            DoCastAOE(SPELL_I);
            context.Repeat();
        });
        ScheduleTimedEvent(9s, [&] { DoCastAOE(SPELL_F); }, 12s, 15s);
    }
    void DamageTaken(Unit*, uint32& damage, DamageEffectType, SpellSchoolMask) override
    {
        if (!_angry && me->HealthBelowPctDamaged(31, damage))
        {
            _angry = true;
            DoCastSelf(SPELL_H, true);
        }
    }
    void UpdateAI(uint32 diff) override
    {
        switch (events.ExecuteEvent())
        {
            case EVENT_A:
                if (!me->GetVictim())
                {
                    events.Repeat(1s);
                    break;
                }
                DoCastVictim(SPELL_A);
                events.Repeat(15s, 20s);
                break;
            case EVENT_B:
                DoCast(target, SPELL_B);
                events.Repeat(IsHeroic() ? 5s : 9s);
                break;
            case EVENT_G:
                DoCastSelf(SPELL_G);
                events.Repeat(30s);
                break;
            case EVENT_HEAL:
                if (HealthBelowPct(60))
                    DoCastSelf(SPELL_J);
                events.Repeat(30s);
                break;
        }
    }
}"""

script = fights.Script(BODY, CONSTS)
got = fights.merge(script.timers())
want = {
    1: ((5000, 10000), (15000, 20000)),     # the retry before the cast doesn't count
    3: ((6000, 6000), (7000, 11000)),
    6: ((9000, 9000), (12000, 15000)),
    7: (None, (30000, 30000)),              # scheduled under a condition: no first use
    9: ((20000, 20000), (20000, 20000)),    # a bare Repeat() is the first delay again
}                                           # and nothing for 10, a heal when hurt
errors = []
if got != want:
    errors.append("timers %s, not %s" % (got, want))
if script.marks() != {75: [4], 50: [4], 30: [8]}:
    errors.append("marks %s" % script.marks())
print("\n".join("ERROR " + e for e in errors) if errors else "script fights test OK")
sys.exit(1 if errors else 0)
