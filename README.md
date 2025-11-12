# Simple Multi-Agent RTL Optimizer

A streamlined RTL optimization framework with specialized agents using knowledge-based few-shot prompting.

## Architecture

### Agent Files
Each agent is a simple class with minimal structure:
- `interface_agent.py` - **NEW** Extracts and enforces module interface preservation (runs first)
- `area_agent.py` - Resource sharing, CSE, dead code elimination, logic minimization
- `power_agent.py` - Clock gating, operand isolation, glitch reduction, switching minimization
- `performance_agent.py` - Pipelining, parallelism, critical path reduction, loop unrolling
- `datapath_agent.py` - Strength reduction, arithmetic optimization, boolean simplification
- `fsm_agent.py` - State minimization, encoding strategies, transition optimization
- `memory_agent.py` - Memory sharing, banking, pipelining, FIFO tuning
- `mux_agent.py` - MUX reduction, decomposition, logic factoring

### Agent Structure
Each agent has:
- `__init__(llm_client)` - Simple initialization with LLM client
- `get_optimization_context(rtl_code, ppa_text, iteration)` - Returns optimization suggestions

### Knowledge-Based Prompting
Each agent includes 2-3 concrete optimization techniques from the knowledge base as few-shot examples:
- Techniques extracted from `knowledge_base/ppa_techniqe_gpt.txt` and `technique_1.txt`
- Agent-specific knowledge focused on their domain
- Clear examples with expected impact

## Usage

### Basic Usage
```bash
cd optimizer-agent-simple
python optimized_agent_simple.py --prob prob_1
```

### With Specific Agents
```bash
python optimized_agent_simple.py --prob prob_1 --agents area,power
```

### With Focus Area
```bash
python optimized_agent_simple.py --prob prob_1 --focus area
```

### View History
```bash
python optimized_agent_simple.py --prob prob_1 --history
```

### View PPA Trends
```bash
python optimized_agent_simple.py --prob prob_1 --analyze
```

## Workflow

1. **Read RTL**: Load base RTL file from `prob_name/prob_name.v`
2. **Extract Interface**: Interface agent extracts module name, inputs, outputs
3. **Load PPA**: Read previous iteration PPA feedback if available
4. **Parallel Agent Analysis**: All agents run in parallel, each providing optimization context
   - Interface agent runs first and provides strict preservation constraints
   - Other agents provide optimization suggestions
5. **Coordinator Synthesis**: LLM combines all suggestions with interface constraints
6. **Interface Validation**: Final code preserves exact module interface (same ports)
7. **Generate Output**: Write optimized code to `prob_name/prob_name_iter_N.v`
8. **Testbench Generation**: First iteration generates testbench (if enabled)
9. **Save Analysis**: Store agent contexts in `analysis/iter_N_agent_context.json`
10. **Update History**: Track iteration in `optimization_history.json`

## Configuration

### Verification Control
```python
VEIRIFICATION_TB_ENABLED = False  # Set to True to enable automated testbench verification
```

### Environment Variables
- `DEFAULT_MODEL` - LLM model to use (default: `anthropic/claude-3.5-sonnet`)
- `OPENROUTER_API_KEY` - OpenRouter API key

## Key Features

- **No RAG**: Direct knowledge injection via few-shot prompts
- **Simple Code**: No OOP inheritance, minimal classes, no fallbacks
- **Parallel Execution**: All agents run simultaneously
- **Comment-Free Output**: Instructs LLM to generate code without comments
- **Manual Verification**: Prints `iverilog` command for manual testing
- **Iteration Tracking**: Maintains history across optimization runs

## Output Files

Each iteration generates:
- `prob_name_iter_N.v` - Optimized RTL code
- `analysis/iter_N_agent_context.json` - Agent suggestions and coordinator prompt
- `optimization_history.json` - Iteration history with strategies and agents used
- `tb_prob_name.v` - Testbench (first iteration only)

## Manual Verification

After each iteration, run the printed command:
```bash
iverilog -o sim.vvp prob_name_iter_N.v tb_prob_name.v && vvp sim.vvp
```

## Design Principles

1. **Simplicity**: Minimal code, no complex abstractions
2. **Knowledge-Driven**: Few-shot prompts with domain-specific techniques
3. **Parallel**: All agents run concurrently for speed
4. **Transparent**: Clear output, manual verification encouraged
5. **Iterative**: Supports multiple optimization iterations with PPA feedback

