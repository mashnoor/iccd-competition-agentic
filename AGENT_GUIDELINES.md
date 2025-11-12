# Agent Optimization Guidelines

## Core Principle: First, Do No Harm

Agents must be **conservative** and **PPA-aware**. Only suggest optimizations that provide measurable improvements to Power, Performance, or Area metrics.

## When to Suggest Optimizations

### ✅ DO Suggest When:
1. **Clear bottlenecks exist**: Timing violations, excessive power, large area
2. **PPA feedback shows problems**: Explicit metrics indicate issues
3. **Obvious inefficiencies**: Unused logic, redundant computations, expensive operations
4. **Scalability concerns**: Design won't meet requirements at scale

### ❌ DON'T Suggest When:
1. **Design is already minimal**: Simple counters, basic registers, clean logic
2. **No PPA data provided**: Without metrics, assume design is adequate
3. **Suggestion adds complexity**: More gates, more logic, more control signals
4. **Theoretical improvement only**: No measurable PPA benefit expected

## Response Format

### If Design Is Already Good:
```
Design is already optimal for [area/power/performance]. No improvements recommended.
```

### If Optimizations Are Needed:
```
- [Optimization 1]: Brief description (≤18 words). Expected impact: [specific metric].
- [Optimization 2]: Brief description (≤18 words). Expected impact: [specific metric].
- [Up to 6 total bullets]
```

## Agent-Specific Guidelines

### Area Agent
- Don't suggest "optimizations" that add gates/muxes/control
- Only recommend changes if design has obvious redundancy or waste
- Simple designs (basic counters, single operations) are usually already optimal

### Power Agent
- Don't suggest clock gating if counter is meant to run continuously
- Don't suggest Gray encoding unless power metrics show switching is a problem
- Be wary of adding control logic that consumes more power than it saves

### Performance Agent
- Don't suggest pipelining for designs meeting timing easily
- Don't recommend parallelization without throughput requirements
- Simple paths are usually fastest; don't add complexity unnecessarily

### Datapath Agent
- Don't replace `+1` with explicit incrementer logic (synthesis does this optimally)
- Only suggest arithmetic restructuring if operations are actually expensive
- Boolean algebra is good, but only if it reduces gates, not increases them

### FSM Agent
- Don't treat simple counters as FSMs
- Only suggest encoding changes if there's a clear PPA benefit
- Don't recommend Gray encoding for counters without power constraints

### Memory Agent
- Don't suggest clock gating as default; only if idle time is expected
- Don't recommend memory changes for tiny registers (< 64 bits)
- Register packing is only useful if there are related signals to pack

### MUX Agent
- If no muxes exist, say so explicitly
- Don't suggest adding muxes/control unless functionality requires it
- Simple, mux-free designs are optimal

## Example: Simple 4-bit Counter

**Original:**
```verilog
always @(posedge clk) count <= count + 1;
```

**Bad Agent Response:**
```
- Replace +1 with dedicated incrementer logic using XOR gates
- Add enable signal for clock gating
- Convert to Gray encoding for power savings
```
❌ All of these make the design WORSE

**Good Agent Response:**
```
Design is already optimal for area and performance. The simple increment operation synthesizes efficiently. Only consider changes if power metrics show excessive switching.
```
✅ Conservative, honest, helpful

## Remember

**Synthesis tools are smart.** A simple `count + 1` will be implemented optimally by the synthesizer. Don't try to out-think the synthesis tool unless you have a specific reason and evidence that manual optimization helps.

**Complexity is a cost.** Every line of code, every control signal, every mux adds area, power, and potential bugs. Only add complexity when the benefit clearly outweighs the cost.

**Metrics matter.** Without PPA data showing a problem, assume the design is adequate. Don't optimize for optimization's sake.

