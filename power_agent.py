"""
Power Optimization Agent - Simple Version

Focuses on clock gating, operand isolation, glitch reduction,
and switching activity minimization.
"""


class PowerAgent:
    """Simple power optimization agent with knowledge-seeded prompts."""
    
    def __init__(self, llm_client):
        self.llm = llm_client
        self.name = "PowerAgent"
    
    def get_optimization_context(self, rtl_code, ppa_text, iteration):
        """
        Generate power optimization context using knowledge-based few-shot prompting.
        
        Args:
            rtl_code: The RTL code to analyze
            ppa_text: PPA feedback from previous iteration (if any)
            iteration: Current iteration number
            
        Returns:
            Optimization context string with suggestions
        """
        knowledge = """
POWER OPTIMIZATION TECHNIQUES (from knowledge base):

1. CLOCK GATING: Turn off the clock to registers or modules when not in use, preventing switching.
   Example: Instead of "always @(posedge clk) q <= d;", use "always @(posedge clk) if (enable) q <= d;"
   Impact: 70%+ dynamic power savings potential in idle blocks.

2. OPERAND ISOLATION (Data Gating): Prevent unnecessary switching in combinational blocks when result not needed.
   Example: Force multiplier inputs to zero when output unused: "assign mult_in = enable ? actual_in : 0;"
   Impact: Significant power savings in large datapaths like multipliers and ALUs.

3. GLITCH REDUCTION: Minimize transient toggles by balancing paths and adding pipeline registers.
   Example: Break long combinational chains with registers to absorb glitches.
   Impact: Glitches can account for 20-40% of dynamic power.

4. GRAY ENCODING: Use Gray code for counters/FSMs so only one bit toggles per transition.
   Example: Replace binary counters with Gray code counters in high-frequency paths.
   Impact: Reduces switching activity and associated power.

5. SWITCHING REDUCTION: Avoid unnecessary signal toggling and prefer synchronous logic.
   Example: Use "if (new_val != old_val) old_val <= new_val;" to prevent redundant assignments.
   Impact: Eliminates needless dynamic power consumption.

6. MULTI-BIT ENABLE GROUPING: Group registers with common enable under single enable signal.
   Example: "if (en) begin reg1<=d1; reg2<=d2; end" allows one clock gate for both.
   Impact: More efficient clock gating with less area overhead.
"""
        
        ppa_context = ""
        if ppa_text and iteration > 1:
            ppa_context = f"\n\nPREVIOUS ITERATION PPA FEEDBACK:\n{ppa_text}\n"
        
        prompt = f"""You are an RTL Power Optimization expert analyzing Verilog code for power reduction opportunities.

{knowledge}

{ppa_context}

RTL CODE TO ANALYZE:
```verilog
{rtl_code}
```

TASK:
Analyze this RTL code and provide specific power optimization suggestions ONLY if improvements are needed.

CRITICAL RULES (ICCD Competition):
1. If design power is acceptable or no PPA data shows high power, respond: "Design power is acceptable. No changes recommended."
2. Do NOT suggest clock gating for continuously running counters/logic without idle periods.
3. Do NOT suggest Gray encoding unless power metrics show switching is a significant problem.
4. Do NOT add control logic that consumes more power than it saves.
5. Only suggest optimizations with measurable power reduction benefit.
6. ALL suggestions must preserve functional equivalence - no behavioral changes allowed.

Focus on identifying:
- Registers with idle periods that could benefit from clock gating
- Large datapaths (multipliers, ALUs) that could use operand isolation
- Long combinational paths prone to glitches
- High-activity counters/FSMs where Gray encoding would help
- Always-on logic with known idle periods
- Unnecessary signal toggling or redundant assignments

Provide concrete, actionable suggestions with:
1. What power optimization to apply
2. Where in the code (specific signals/modules/always blocks)
3. Expected power impact (dynamic/static)

IMPORTANT RESPONSE RULES:
- Do not repeat or quote the provided RTL code in your answer.
- Summaries should reference signals/modules verbally only.
- Use at most 6 concise bullet points; each bullet ≤ 18 words.
- No preambles, tables, or markdown fences. Keep it terse and specific.
- Keep total response under ~800 characters.

DO NOT provide full rewritten code. Provide optimization suggestions and context only.
"""
        
        response = self.llm.query(prompt, max_tokens=2000, temperature=0.4)
        return response if response else "No power optimization suggestions generated."

