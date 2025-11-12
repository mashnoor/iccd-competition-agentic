"""
Area Optimization Agent - Simple Version

Focuses on resource sharing, common subexpression elimination, 
dead code elimination, and logic minimization.
"""


class AreaAgent:
    """Simple area optimization agent with knowledge-seeded prompts."""
    
    def __init__(self, llm_client):
        self.llm = llm_client
        self.name = "AreaAgent"
    
    def get_optimization_context(self, rtl_code, ppa_text, iteration):
        """
        Generate area optimization context using knowledge-based few-shot prompting.
        
        Args:
            rtl_code: The RTL code to analyze
            ppa_text: PPA feedback from previous iteration (if any)
            iteration: Current iteration number
            
        Returns:
            Optimization context string with suggestions
        """
        knowledge = """
AREA OPTIMIZATION TECHNIQUES (from knowledge base):

1. RESOURCE SHARING: Use one hardware resource to perform multiple operations at different times to save area.
   Example: If an RTL design does two additions in different phases, they could be time-multiplexed through 
   one adder instead of instantiating two separate adders. This reduces area and power at the expense of throughput.

2. COMMON SUBEXPRESSION ELIMINATION (CSE): Identify identical calculations used multiple times and compute them only once.
   Example: If expression (A*B + C*D) appears in several places, computing it once and reusing the result saves logic.

3. DEAD CODE ELIMINATION: Remove logic that is unused or does not affect primary outputs.
   Example: Eliminate unused signals, registers that never propagate, or debugging code.

4. CONSTANT PROPAGATION AND FOLDING: Resolve constant values at compile-time so logic can be simplified.
   Example: If inputs are constant, hardwire those values, allowing synthesis to remove corresponding logic.

5. LOGIC SIMPLIFICATION: Apply Boolean algebra to achieve simpler expressions.
   Example: Eliminate redundant terms, factor expressions, or simplify comparison structures.

6. STRENGTH REDUCTION: Replace expensive operations with cheaper equivalents.
   Example: Replace multiply/divide by powers of two with bit shifts.

7. REGISTER REDUCTION: Merge or eliminate redundant registers where possible.
   Example: If a register just passes through a value unchanged, it may be removable.
"""
        
        ppa_context = ""
        if ppa_text and iteration > 1:
            ppa_context = f"\n\nPREVIOUS ITERATION PPA FEEDBACK:\n{ppa_text}\n"
        
        prompt = f"""You are an RTL Area Optimization expert analyzing Verilog code for optimization opportunities.

{knowledge}

{ppa_context}

RTL CODE TO ANALYZE:
```verilog
{rtl_code}
```

TASK:
Analyze this RTL code and provide specific area optimization suggestions ONLY if improvements are needed.

CRITICAL RULES (ICCD Competition):
1. If design is already minimal/efficient, respond: "Design is already area-optimal. No changes recommended."
2. Do NOT suggest changes that add gates, muxes, or control logic without clear area reduction.
3. Simple designs (basic counters, single operations, minimal logic) are usually already optimal.
4. Only suggest optimizations with measurable area reduction benefit.
5. ALL suggestions must preserve functional equivalence - no behavioral changes allowed.

Focus on identifying:
- Duplicate computations that can be shared (CSE)
- Unused signals or dead code
- Resource sharing opportunities (multiple adders/multipliers at different times)
- Constants that can be folded or propagated
- Expensive operations replaceable with simpler equivalents
- Redundant logic or registers

OUTPUT RULES:
- If no optimizations needed, say so explicitly in one sentence
- Otherwise, use at most 6 concise bullet points (≤18 words each)
- Do not quote RTL; reference signals/modules verbally only
- No preambles, tables, or markdown fences
- Keep total response under ~800 characters

DO NOT provide full rewritten code. Provide optimization suggestions and context only.
"""
        
        response = self.llm.query(prompt, max_tokens=2000, temperature=0.4)
        return response if response else "No area optimization suggestions generated."

