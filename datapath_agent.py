"""
Datapath Optimization Agent - Simple Version

Focuses on arithmetic optimization, strength reduction,
boolean simplification, and computational efficiency.
"""


class DatapathAgent:
    """Simple datapath optimization agent with knowledge-seeded prompts."""
    
    def __init__(self, llm_client):
        self.llm = llm_client
        self.name = "DatapathAgent"
    
    def get_optimization_context(self, rtl_code, ppa_text, iteration):
        """
        Generate datapath optimization context using knowledge-based few-shot prompting.
        
        Args:
            rtl_code: The RTL code to analyze
            ppa_text: PPA feedback from previous iteration (if any)
            iteration: Current iteration number
            
        Returns:
            Optimization context string with suggestions
        """
        knowledge = """
DATAPATH OPTIMIZATION TECHNIQUES (from knowledge base):

1. STRENGTH REDUCTION: Replace expensive operations with cheaper equivalents.
   Example: Replace multiply/divide by powers of two with bit shifts (x * 4 → x << 2).
   Example: Use adders and shifters instead of constant multipliers.
   Impact: Reduces gate complexity and improves timing.

2. OPTIMIZED ARITHMETIC STRUCTURES: Choose efficient arithmetic implementations.
   Example: Use carry-save adders, Wallace trees for multi-operand addition.
   Example: Apply algebraic simplifications like (X-Y)*(X+Y) = X² - Y².
   Impact: Reduces area and improves performance of arithmetic blocks.

3. BOOLEAN SIMPLIFICATION: Manually refactor combinational logic using boolean algebra.
   Example: Eliminate redundant terms, factor expressions, simplify comparisons.
   Example: Use Karnaugh maps for small logic blocks.
   Impact: Reduces gate count and logic depth.

4. MULTIPLEXER OPTIMIZATION: Restructure large multiplexers to reduce logic levels.
   Example: Factor out common computations from mux branches.
   Example: Split large mux into tree of smaller muxes to shorten critical paths.
   Impact: Improves timing and reduces area.

5. CONSTANT FOLDING AND PROPAGATION: Resolve constants at compile time.
   Example: If input is constant, hardwire and let synthesis remove unused logic.
   Example: Replace constant multipliers with shift-add networks.
   Impact: Significantly reduces area for constant operations.

6. OPTIMIZED COMPARISON: Use efficient comparison structures.
   Example: Replace complex if-else chains with simpler binary encoders/decoders.
   Example: Use magnitude comparators instead of subtraction for comparisons.
   Impact: Reduces logic depth and area.
"""
        
        ppa_context = ""
        if ppa_text and iteration > 1:
            ppa_context = f"\n\nPREVIOUS ITERATION PPA FEEDBACK:\n{ppa_text}\n"
        
        prompt = f"""You are an RTL Datapath Optimization expert analyzing Verilog code for computational efficiency.

{knowledge}

{ppa_context}

RTL CODE TO ANALYZE:
```verilog
{rtl_code}
```

TASK:
Analyze this RTL code and provide specific datapath optimization suggestions ONLY if improvements are needed.

CRITICAL RULES (ICCD Competition):
1. If design is already efficient, respond: "Datapath is already optimal. No changes recommended."
2. Do NOT replace simple operations like +1 with manual logic (synthesis handles this optimally).
3. Do NOT suggest changes that add gates/complexity without clear benefit.
4. Simple arithmetic (increment, basic adds) is usually already optimal as written.
5. Only suggest optimizations with measurable area/timing/complexity benefit.
6. ALL suggestions must preserve functional equivalence - no behavioral changes allowed.

Focus on identifying:
- Expensive operations (multiply, divide) replaceable with shifts/adds
- Complex arithmetic that can use better structures (carry-save, Wallace trees)
- Boolean logic that can be simplified through algebra
- Large or inefficient multiplexers that can be restructured
- Constants that can be folded or propagated
- Redundant comparisons or arithmetic operations

OUTPUT RULES:
- If no optimizations needed, say so explicitly in one sentence
- Otherwise, use at most 6 concise bullet points (≤18 words each)
- Do not quote RTL; reference signals/modules verbally only
- No preambles, tables, or markdown fences
- Keep total response under ~800 characters

DO NOT provide full rewritten code. Provide optimization suggestions and context only.
"""
        
        response = self.llm.query(prompt, max_tokens=2000, temperature=0.4)
        return response if response else "No datapath optimization suggestions generated."

