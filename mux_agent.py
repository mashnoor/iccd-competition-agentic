"""
Multiplexer Optimization Agent - Simple Version

Focuses on mux reduction, decomposition,
and multiplexer structure optimization.
"""


class MUXAgent:
    """Simple MUX optimization agent with knowledge-seeded prompts."""
    
    def __init__(self, llm_client):
        self.llm = llm_client
        self.name = "MUXAgent"
    
    def get_optimization_context(self, rtl_code, ppa_text, iteration):
        """
        Generate MUX optimization context using knowledge-based few-shot prompting.
        
        Args:
            rtl_code: The RTL code to analyze
            ppa_text: PPA feedback from previous iteration (if any)
            iteration: Current iteration number
            
        Returns:
            Optimization context string with suggestions
        """
        knowledge = """
MULTIPLEXER OPTIMIZATION TECHNIQUES (from knowledge base):

1. MUX REDUCTION: Remove or combine multiplexers when possible.
   Example: If two branches of a mux share common computations, factor those out.
   Example: If mux select is constant in some contexts, eliminate the mux.
   Impact: Reduces logic area and improves timing by removing unnecessary selection logic.

2. MUX DECOMPOSITION: Split large multiplexers into tree of smaller muxes.
   Example: Replace 16:1 mux with tree of 4:1 muxes or 2:1 muxes.
   Impact: Shortens critical path by reducing logic levels, improves timing.

3. COMMON LOGIC FACTORING: Factor common computations out of mux branches.
   Example: If "mux_out = sel ? (A + B) : (A + C)", factor A: "mux_out = A + (sel ? B : C)".
   Impact: Reduces duplicated logic, saves area and power.

4. PRIORITY ENCODING OPTIMIZATION: Optimize priority-encoded mux structures (if-else chains).
   Example: Balance if-else tree instead of long serial chain.
   Example: Use case statement instead of nested if-else for better synthesis.
   Impact: Improves timing and makes logic more synthesis-friendly.

5. ONE-HOT MUX OPTIMIZATION: For one-hot selects, use OR of ANDed terms instead of tree.
   Example: If select signals are mutually exclusive one-hot, use simpler OR structure.
   Impact: Reduces logic depth for one-hot encoded selections.

6. MUX-BASED FSM OPTIMIZATION: Optimize FSMs implemented with muxes.
   Example: Restructure next-state mux trees for better balance.
   Impact: Improves FSM timing and reduces area.
"""
        
        ppa_context = ""
        if ppa_text and iteration > 1:
            ppa_context = f"\n\nPREVIOUS ITERATION PPA FEEDBACK:\n{ppa_text}\n"
        
        prompt = f"""You are an RTL Multiplexer Optimization expert analyzing Verilog code for mux efficiency.

{knowledge}

{ppa_context}

RTL CODE TO ANALYZE:
```verilog
{rtl_code}
```

TASK:
Analyze this RTL code and provide specific multiplexer optimization suggestions ONLY if improvements are needed.

CRITICAL RULES (ICCD Competition):
1. If no multiplexers exist, respond: "No multiplexers detected. No mux optimizations applicable."
2. Do NOT suggest adding muxes/control signals to simple designs without them.
3. Do NOT recommend changes that add complexity without clear benefit.
4. Simple, mux-free designs are often optimal as written.
5. Only suggest optimizations with measurable benefit to area/timing/logic depth.
6. ALL suggestions must preserve functional equivalence - no behavioral changes allowed.

Focus on identifying:
- Large multiplexers (wide or many inputs) that could be decomposed
- Mux branches with common logic that can be factored
- Redundant or constant-select muxes that can be eliminated
- Long if-else chains that could be balanced or converted to case
- One-hot select scenarios that could use simpler structures
- Opportunities to share logic across mux branches

OUTPUT RULES:
- If no muxes or no optimizations needed, say so explicitly in one sentence
- Otherwise, use at most 6 concise bullet points (≤18 words each)
- Do not quote RTL; reference signals/modules verbally only
- No preambles, tables, or markdown fences
- Keep total response under ~800 characters

DO NOT provide full rewritten code. Provide optimization suggestions and context only.
"""
        
        response = self.llm.query(prompt, max_tokens=2000, temperature=0.4)
        return response if response else "No MUX optimization suggestions generated."

