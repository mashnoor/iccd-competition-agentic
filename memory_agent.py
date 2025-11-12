"""
Memory Optimization Agent - Simple Version

Focuses on memory sharing, banking, pipelining,
and storage efficiency.
"""


class MemoryAgent:
    """Simple memory optimization agent with knowledge-seeded prompts."""
    
    def __init__(self, llm_client):
        self.llm = llm_client
        self.name = "MemoryAgent"
    
    def get_optimization_context(self, rtl_code, ppa_text, iteration):
        """
        Generate memory optimization context using knowledge-based few-shot prompting.
        
        Args:
            rtl_code: The RTL code to analyze
            ppa_text: PPA feedback from previous iteration (if any)
            iteration: Current iteration number
            
        Returns:
            Optimization context string with suggestions
        """
        knowledge = """
MEMORY OPTIMIZATION TECHNIQUES (from knowledge base):

1. MEMORY SHARING AND REUSE: Combine or time-multiplex memory blocks to save area.
   Example: Merge two single-port RAMs into one dual-port RAM if timing allows.
   Example: Use unified memory with shared address lines if accesses are mutually exclusive.
   Impact: Reduces total memory area, potentially increases control complexity.

2. MEMORY BANKING: Split large memories into smaller banks for parallel access and reduced power.
   Example: Divide 1K×32 RAM into 4 banks of 256×32 for parallel access.
   Impact: Improves performance (parallel access), reduces active power (smaller banks = less capacitance).

3. MEMORY PIPELINING: Add pipeline stages for memory read/write to meet timing.
   Example: Insert registers on memory address/data paths for multi-cycle latency.
   Impact: Enables higher clock frequencies for large memories, adds latency.

4. REGISTER PACKING (Multi-bit Registers): Group related signals into vectors for efficient implementation.
   Example: Use "reg [N-1:0] vector" instead of N separate single-bit regs.
   Impact: Better synthesis mapping to multi-bit register cells, lower power per bit.

5. FIFO DEPTH AND MEMORY SIZE TUNING: Right-size buffers and memories based on actual usage.
   Example: Reduce FIFO depth from 16 to 8 if profiling shows max usage is 6.
   Example: Trim unused bits from data buses (e.g., 32-bit bus only using lower 16 bits).
   Impact: Direct area savings by eliminating over-provisioned storage.

6. USE OF BLOCK RAM/MEMORY IPs: Infer efficient memory primitives for target platform.
   Example: Write synchronous RAM code to infer Block RAM on FPGA instead of flip-flops.
   Example: Use dual-port RAM where both ports are needed instead of two single-port RAMs.
   Impact: Massive area and power savings vs. flip-flop-based implementation.

7. CLOCK GATING FOR MEMORY: Disable memory clocks when not accessed.
   Example: Add write enable guards to prevent unnecessary memory activity.
   Impact: Reduces dynamic power in idle memory blocks.
"""
        
        ppa_context = ""
        if ppa_text and iteration > 1:
            ppa_context = f"\n\nPREVIOUS ITERATION PPA FEEDBACK:\n{ppa_text}\n"
        
        prompt = f"""You are an RTL Memory Optimization expert analyzing Verilog code for storage efficiency.

{knowledge}

{ppa_context}

RTL CODE TO ANALYZE:
```verilog
{rtl_code}
```

TASK:
Analyze this RTL code and provide specific memory optimization suggestions ONLY if improvements are needed.

CRITICAL RULES (ICCD Competition):
1. If no memory structures exist or design is optimal, respond: "No memory structures detected or already optimal."
2. Do NOT suggest clock gating for continuously running counters/registers.
3. Do NOT recommend changes for tiny registers (<64 bits) already implemented as flip-flops.
4. Do NOT suggest memory techniques for simple counters or single registers.
5. Only suggest optimizations with measurable benefit to area/power/timing.
6. ALL suggestions must preserve functional equivalence - no behavioral changes allowed.

Focus on identifying:
- Memory structures (register files, RAMs, FIFOs, buffers)
- Opportunities to share or merge memory blocks
- Over-sized memories or FIFOs that could be trimmed
- Memories that could be banked for better performance/power
- Memories needing pipelining for timing closure
- Flip-flop arrays that should infer Block RAM
- Opportunities for clock gating on memory blocks with idle periods

OUTPUT RULES:
- If no memory structures or no optimizations needed, say so explicitly in one sentence
- Otherwise, use at most 6 concise bullet points (≤18 words each)
- Do not quote RTL; reference signals/modules verbally only
- No preambles, tables, or markdown fences
- Keep total response under ~800 characters

DO NOT provide full rewritten code. Provide optimization suggestions and context only.
"""
        
        response = self.llm.query(prompt, max_tokens=2000, temperature=0.4)
        return response if response else "No memory optimization suggestions generated."

