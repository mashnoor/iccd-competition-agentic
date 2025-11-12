"""
FSM Optimization Agent - Simple Version

Focuses on state minimization, encoding strategies,
and finite state machine efficiency.
"""


class FSMAgent:
    """Simple FSM optimization agent with knowledge-seeded prompts."""
    
    def __init__(self, llm_client):
        self.llm = llm_client
        self.name = "FSMAgent"
    
    def get_optimization_context(self, rtl_code, ppa_text, iteration):
        """
        Generate FSM optimization context using knowledge-based few-shot prompting.
        
        Args:
            rtl_code: The RTL code to analyze
            ppa_text: PPA feedback from previous iteration (if any)
            iteration: Current iteration number
            
        Returns:
            Optimization context string with suggestions
        """
        knowledge = """
FSM OPTIMIZATION TECHNIQUES (from knowledge base):

1. STATE MINIMIZATION: Merge states that are functionally equivalent or redundant.
   Example: If two states have identical outputs and same next-state logic, merge them.
   Example: Remove unused or unreachable states that simplify the logic.
   Impact: Reduces flip-flop count and simplifies next-state logic.

2. STATE ENCODING OPTIMIZATION: Choose optimal state bit assignment strategy.
   ONE-HOT ENCODING: One flip-flop per state, simpler/faster next-state logic.
     Example: For 8 states, use 8 bits (each state = one bit high).
     Impact: More flip-flops but faster, simpler logic. Best for speed-critical FSMs.
   BINARY ENCODING: Log2(N) flip-flops for N states, compact but requires decoding.
     Example: For 8 states, use 3 bits (000, 001, 010, ..., 111).
     Impact: Fewer flip-flops but more complex next-state logic. Best for area optimization.
   GRAY ENCODING: Only one bit changes per transition, reduces switching.
     Example: 00 → 01 → 11 → 10 (only one bit flips each step).
     Impact: Lower power consumption from reduced switching activity.

3. TRANSITION OPTIMIZATION: Simplify state transition logic.
   Example: Consolidate overlapping conditions in case statements.
   Example: Remove redundant transitions or default to simpler paths.
   Impact: Reduces combinational logic complexity and improves timing.

4. OUTPUT LOGIC OPTIMIZATION: Optimize Moore vs Mealy FSM structure.
   Moore: Outputs depend only on current state (registered outputs, glitch-free).
   Mealy: Outputs depend on state and inputs (faster response but may glitch).
   Impact: Choose based on timing requirements and glitch sensitivity.

5. FSM PARTITIONING: Split complex FSMs into smaller, parallel sub-FSMs.
   Example: Separate control FSM from datapath FSM if independent.
   Impact: Reduces logic complexity per FSM, improves synthesis optimization.
"""
        
        ppa_context = ""
        if ppa_text and iteration > 1:
            ppa_context = f"\n\nPREVIOUS ITERATION PPA FEEDBACK:\n{ppa_text}\n"
        
        prompt = f"""You are an RTL FSM Optimization expert analyzing Verilog code for state machine efficiency.

{knowledge}

{ppa_context}

RTL CODE TO ANALYZE:
```verilog
{rtl_code}
```

TASK:
Analyze this RTL code and provide specific FSM optimization suggestions ONLY if improvements are needed.

CRITICAL RULES (ICCD Competition):
1. If no FSM exists (e.g., simple counters, registers), respond: "No FSM detected. No FSM optimizations applicable."
2. Do NOT treat simple counters as FSMs requiring encoding changes.
3. Do NOT suggest Gray encoding for counters unless power metrics show it's needed.
4. Do NOT recommend encoding changes without clear PPA benefit.
5. Only suggest optimizations with measurable benefit to area/timing/power.
6. ALL suggestions must preserve functional equivalence - no behavioral changes allowed.

Focus on identifying:
- State machines and their encoding (one-hot, binary, gray)
- Redundant or unreachable states that can be merged/removed
- Opportunities for better state encoding based on PPA goals
- Simplifying state transition logic (overlapping conditions, default cases)
- Optimizing output logic (Moore vs Mealy tradeoffs)
- Splitting complex FSMs into simpler parallel sub-FSMs

OUTPUT RULES:
- If no FSM or no optimizations needed, say so explicitly in one sentence
- Otherwise, use at most 6 concise bullet points (≤18 words each)
- Do not quote RTL; reference signals/modules verbally only
- No preambles, tables, or markdown fences
- Keep total response under ~800 characters

DO NOT provide full rewritten code. Provide optimization suggestions and context only.
"""
        
        response = self.llm.query(prompt, max_tokens=2000, temperature=0.4)
        return response if response else "No FSM optimization suggestions generated."

