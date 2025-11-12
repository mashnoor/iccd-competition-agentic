"""
Performance Optimization Agent - Simple Version

Focuses on pipelining, parallelism, critical path reduction,
and throughput improvements.
"""


class PerformanceAgent:
    """Simple performance optimization agent with knowledge-seeded prompts."""
    
    def __init__(self, llm_client):
        self.llm = llm_client
        self.name = "PerformanceAgent"
    
    def get_optimization_context(self, rtl_code, ppa_text, iteration):
        """
        Generate performance optimization context using knowledge-based few-shot prompting.
        
        Args:
            rtl_code: The RTL code to analyze
            ppa_text: PPA feedback from previous iteration (if any)
            iteration: Current iteration number
            
        Returns:
            Optimization context string with suggestions
        """
        knowledge = """
PERFORMANCE OPTIMIZATION TECHNIQUES (from knowledge base):

1. PIPELINING: Insert registers at strategic points to break long combinational paths into multiple stages.
   Example: Split a long arithmetic operation into 2-3 stages with registers between them.
   Impact: Enables higher clock frequency by reducing critical path length. Increases throughput significantly.

2. PARALLELISM AND CONCURRENCY: Perform independent operations in parallel hardware units instead of serially.
   Example: Unroll a sequential loop to create parallel processing lanes (e.g., process 4 items simultaneously).
   Impact: N× throughput increase at cost of N× area. Best for throughput-critical designs.

3. CRITICAL PATH REDUCTION: Identify and optimize the slowest logic path limiting clock speed.
   Example: Balance adder trees (Wallace tree) instead of linear cascade, split complex conditions into stages.
   Impact: Direct improvement to maximum achievable clock frequency.

4. RETIMING AND REGISTER BALANCING: Reposition registers across combinational logic to balance stage loads.
   Example: Add extra register stage in long path to allow tools to distribute logic more evenly.
   Impact: Achieve target clock period with minimal additional registers.

5. LOOP UNROLLING: Create more parallel hardware from iterations for higher throughput.
   Example: Unroll 10-iteration loop into 10 parallel copies computing in 1 cycle (vs 10 cycles serial).
   Impact: 10× throughput increase, 10× area increase.

6. OUT-OF-ORDER/PIPELINED CONTROL: Allow concurrent operations in state machines.
   Example: While one transaction finishes, another begins in parallel (pipelined state machine).
   Impact: Significantly increases throughput for transaction-heavy designs.
"""
        
        ppa_context = ""
        if ppa_text and iteration > 1:
            ppa_context = f"\n\nPREVIOUS ITERATION PPA FEEDBACK:\n{ppa_text}\n"
        
        prompt = f"""You are an RTL Performance Optimization expert analyzing Verilog code for speed and throughput improvements.

{knowledge}

{ppa_context}

RTL CODE TO ANALYZE:
```verilog
{rtl_code}
```

TASK:
Analyze this RTL code and provide specific performance optimization suggestions ONLY if improvements are needed.

CRITICAL RULES (ICCD Competition):
1. If timing is met with margin or no PPA data shows timing issues, respond: "Design meets timing. No changes recommended."
2. Do NOT suggest pipelining for simple designs meeting timing easily.
3. Do NOT recommend parallelization without throughput requirements or bottlenecks.
4. Simple paths are usually fastest; do NOT add complexity unnecessarily.
5. Only suggest optimizations with measurable frequency/throughput benefit.
6. ALL suggestions must preserve functional equivalence - no behavioral changes allowed.

Focus on identifying:
- Long combinational paths that could be pipelined (if timing violations exist)
- Sequential operations that could be parallelized (if throughput is bottleneck)
- Critical path bottlenecks (deep logic chains, wide multiplexers)
- Opportunities for loop unrolling or parallel processing (if needed for throughput)
- State machines that could be pipelined or made concurrent (if performance critical)
- Unbalanced pipeline stages or excessive logic depth

OUTPUT RULES:
- If no optimizations needed, say so explicitly in one sentence
- Otherwise, use at most 6 concise bullet points (≤18 words each)
- Do not quote RTL; reference signals/modules verbally only
- No preambles, tables, or markdown fences
- Keep total response under ~800 characters

DO NOT provide full rewritten code. Provide optimization suggestions and context only.
"""
        
        response = self.llm.query(prompt, max_tokens=2000, temperature=0.4)
        return response if response else "No performance optimization suggestions generated."

