# ICCD Competition Alignment Updates

## Summary
Updated all agents and the coordinator prompt to align with ICCD LLMs for Hardware Design Challenge rules.

## Key Competition Rules Embedded

### 1. NO FUNCTIONAL CHANGES (Critical)
- All agent prompts now include: "ALL suggestions must preserve functional equivalence - no behavioral changes allowed"
- Coordinator explicitly states: "Output behavior must be identical to original for all valid inputs"
- This is the #1 disqualification reason - emphasized everywhere

### 2. NO I/O PORT CHANGES (Critical)
- Interface Agent already enforces strict port preservation
- Coordinator states: "Do not add, remove, or rename any ports"
- All port directions and widths must remain identical

### 3. PRESERVE MODULE NAMES (Critical)
- Interface Agent extracts and enforces exact module names
- Coordinator requires: "Keep exact module names as specified"
- File name must match module name (handled at submission time)

### 4. SINGLE FILE OUTPUT (Required)
- Coordinator instructs: "All submodules must be inline in the same output"
- No multi-file designs allowed per competition rules

### 5. SYNTHESIZABLE ONLY (Required)
- Coordinator states: "Use only synthesizable SystemVerilog/Verilog constructs"
- Agents trained to avoid non-synthesizable suggestions
- No $display, #delay, or other simulation-only constructs

## Updates Made

### Coordinator Prompt (`optimized_agent_simple.py`)
```
CRITICAL COMPETITION RULES (Must Follow):
1. NO FUNCTIONAL CHANGES: Output behavior must be identical to original
2. NO I/O CHANGES: Do not add, remove, or rename any ports
3. PRESERVE MODULE NAMES: Keep exact module names as specified
4. SINGLE FILE: All submodules must be inline in the same output
5. SYNTHESIZABLE ONLY: Use only synthesizable constructs

OPTIMIZATION GOAL:
Improve Power, Performance, and Area (PPA) through:
- Logic simplification and reduction
- Efficient arithmetic structures
- Clock gating and power optimization (only where beneficial)
- Critical path optimization (only if timing issues exist)
- Resource sharing and area reduction

IMPORTANT:
- Only apply suggestions that measurably improve PPA
- If design is already optimal, keep it unchanged
- Do not add complexity without clear benefit
- Preserve functional equivalence at all costs
```

### All Agent Prompts
Added to each agent's CRITICAL RULES section:
```
CRITICAL RULES (ICCD Competition):
[... existing rules ...]
6. ALL suggestions must preserve functional equivalence - no behavioral changes allowed.
```

This appears in:
- `area_agent.py`
- `power_agent.py`
- `performance_agent.py`
- `datapath_agent.py`
- `fsm_agent.py`
- `memory_agent.py`
- `mux_agent.py`

### Interface Agent
Already compliant - enforces:
- Exact module name preservation
- No port additions/removals/renames
- Port direction and width preservation

## Competition-Specific Behaviors

### What Gets Accepted ✅
1. **Logic simplification** that reduces gates while preserving function
2. **Resource sharing** that reduces area without changing behavior
3. **Clock gating** on idle logic (if detectable idle periods exist)
4. **Critical path optimization** through logic restructuring (if timing issues exist)
5. **Power optimization** through encoding changes (if proven beneficial by metrics)
6. **Keeping design unchanged** if already optimal

### What Gets Rejected ❌
1. **Functional changes** - any difference in output waveform vs golden reference
2. **Port changes** - adding, removing, or renaming any I/O
3. **Module name changes** - must match original exactly
4. **Multiple files** - all code must be in single .sv file
5. **Non-synthesizable constructs** - $display, delays, etc.
6. **Complexity without benefit** - adding gates/control that doesn't improve PPA

## Testing Checklist

Before submission to competition portal:

- [ ] Module name matches original file name
- [ ] All I/O ports identical to original (name, direction, width)
- [ ] Single .sv file with all submodules inline
- [ ] Only synthesizable constructs used
- [ ] Functional equivalence verified (if possible with local tools)
- [ ] PPA improvement expected based on metrics

## Usage for Competition

### Standard Workflow
```bash
# 1. Place competition RTL in prob_X/prob_X.v
cd optimizer-agent-simple

# 2. (Optional) Add ppa.txt with baseline metrics
# prob_X/ppa.txt

# 3. Run single-pass optimization
python optimized_agent_simple.py --prob prob_X --single True

# 4. Review generated prob_X/prob_X_optim.v
# 5. Verify functional equivalence
# 6. Submit to competition portal
```

### Iterative Workflow (if time permits)
```bash
# 1. Run iteration 1
python optimized_agent_simple.py --prob prob_X

# 2. Synthesize prob_X_iter_1.v and get PPA
# 3. Save PPA as prob_X_iter_1_ppa.txt

# 4. Run iteration 2 (uses PPA feedback)
python optimized_agent_simple.py --prob prob_X

# 5. Continue until PPA improvements plateau
```

## Alignment with Competition Scoring

The competition evaluates:
- **Power**: Dynamic and static power consumption
- **Performance**: Timing/frequency after synthesis
- **Area**: Logic utilization (LUTs, FFs, etc.)

Our agents now:
1. ✅ Only suggest changes with measurable PPA benefit
2. ✅ Recognize when designs are already optimal
3. ✅ Preserve functional equivalence strictly
4. ✅ Follow all competition submission rules
5. ✅ Focus on proven optimization techniques

## Competition Day Strategy

1. **Start conservative**: Use `--single True` for quick first pass
2. **Verify equivalence**: Test locally if tools available
3. **Submit baseline**: Get initial PPA from platform
4. **Iterate carefully**: Use PPA feedback for targeted improvements
5. **Multiple submissions**: Platform accepts multiple; best score counts
6. **Time management**: Don't over-optimize already-good designs

## Risk Mitigation

### High Risk (Avoid)
- Adding control logic without clear benefit
- Gray encoding without power problem evidence
- Pipelining simple paths meeting timing
- Any change that might affect functionality

### Low Risk (Safe to Try)
- Logic simplification and CSE
- Dead code elimination
- Resource sharing (proven equivalent resources)
- Constant propagation and folding

### Medium Risk (Verify Carefully)
- Clock gating (verify idle periods exist)
- Arithmetic restructuring (verify equivalence)
- FSM encoding changes (verify state coverage)
- Critical path changes (verify timing improvement)

## Files Modified

1. `optimized_agent_simple.py` - Competition-aware coordinator prompt
2. `area_agent.py` - Added functional equivalence rule
3. `power_agent.py` - Added functional equivalence rule
4. `performance_agent.py` - Added functional equivalence rule
5. `datapath_agent.py` - Added functional equivalence rule
6. `fsm_agent.py` - Added functional equivalence rule
7. `memory_agent.py` - Added functional equivalence rule
8. `mux_agent.py` - Added functional equivalence rule

All changes maintain backward compatibility while adding competition-specific safeguards.

