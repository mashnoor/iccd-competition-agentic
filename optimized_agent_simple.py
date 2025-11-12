#!/usr/bin/env python3

import argparse
import json
import logging
import os
import re
import sys
from concurrent.futures import ThreadPoolExecutor, as_completed

from dotenv import load_dotenv

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
SRC_DIR = os.path.join(BASE_DIR, "..", "optimizer-agent", "src")

if SRC_DIR not in sys.path:
    sys.path.insert(0, SRC_DIR)

from utils.file_manager import FileManager  
from utils.history_tracker import HistoryTracker  
from coordinator.ppa_analyzer import PPAAnalyzer  
from rtl.testbench_generator import TestbenchGenerator  
from llm.openrouter_client import OpenRouterClient  

from area_agent import AreaAgent  
from power_agent import PowerAgent  
from performance_agent import PerformanceAgent  
from datapath_agent import DatapathAgent  
from fsm_agent import FSMAgent  
from memory_agent import MemoryAgent  
from mux_agent import MUXAgent  
from interface_agent import InterfaceAgent  

VEIRIFICATION_TB_ENABLED = False

# Maximum tokens for LLM output generation
# Set high to ensure complete code generation for large files (e.g., picorv32)
MAX_OUTPUT_TOKENS = 32000

# Mapping from prob_n to the corresponding optimal output filename from taskn
# This maps problem directories to their corresponding task file names.
# 
# Usage example:
#   python optimized_agent_simple.py --prob prob_7 --single True
#   - Reads from: prob_7/prob_7.v
#   - Writes to: prob_7/crossbar_switch.sv (from mapping below)
#
# For iterative mode:
#   - Writes to: prob_7/crossbar_switch_iter_1.sv, crossbar_switch_iter_2.sv, etc.
PROBLEM_TO_TASK_MAPPING = {
    "prob_1": "accu.sv",
    "prob_2": "sequence_detector.sv",
    "prob_3": "aes.sv",
    "prob_4": "picorv32.sv",
    "prob_5": "noc_router.sv",
    "prob_6": "cordic_engine.sv",
    "prob_7": "crossbar_switch.sv",
    "prob_8": "i2c_master.sv",
    "prob_9": "shift18.sv",
    "prob_10": "onehot_mux.sv",
    "prob_11": "comparator_4bit.sv",
    "prob_12": "pwm10.sv",
    "prob_13": "seq_detector_1011.sv",
    "prob_14": "alu8.sv",
    "prob_15": "updown_counter.sv",
}

AGENT_MODEL_ENV_VARS = {
    "Interface": "INTERFACE_MODEL",
    "Area": "AREA_MODEL",
    "Power": "POWER_MODEL",
    "Performance": "PERFORMANCE_MODEL",
    "Datapath": "DATAPATH_MODEL",
    "FSM": "FSM_MODEL",
    "Memory": "MEMORY_MODEL",
    "MUX": "MUX_MODEL",
}

AGENT_CLASS_MAP = [
    ("Interface", InterfaceAgent),
    ("Area", AreaAgent),
    ("Power", PowerAgent),
    ("Performance", PerformanceAgent),
    ("Datapath", DatapathAgent),
    ("FSM", FSMAgent),
    ("Memory", MemoryAgent),
    ("MUX", MUXAgent),
]


def parse_bool_arg(value):
    """Parse boolean CLI arguments accepting various truthy strings."""
    if value is None:
        return False
    if isinstance(value, bool):
        return value
    return str(value).strip().lower() in {"true", "1", "yes", "y"}


def create_agent_instances(default_model):
    """Create and return all agent instances with model-specific clients."""
    client_cache = {}
    agent_instances = {}
    agent_models = {}

    for agent_name, agent_cls in AGENT_CLASS_MAP:
        env_var = AGENT_MODEL_ENV_VARS.get(agent_name)
        configured_model = os.getenv(env_var) if env_var else None
        model_name = configured_model or default_model
        agent_models[agent_name] = model_name

        if model_name not in client_cache:
            client_cache[model_name] = OpenRouterClient(model=model_name)

        agent_instances[agent_name] = agent_cls(client_cache[model_name])

    for agent_name, model_name in agent_models.items():
        logging.info("Agent %s using model: %s", agent_name, model_name)

    return agent_instances


def extract_code_block(text: str) -> str:
    pattern = r"```(?:verilog|systemverilog)?\s*\n(.*?)```"
    match = re.search(pattern, text, re.DOTALL)
    if match:
        return match.group(1).strip()
    return text.strip()


def remove_verilog_comments(code: str) -> str:
    lines = []
    for line in code.splitlines():
        stripped = line.strip()
        if stripped.startswith("//"):
            continue
        lines.append(line)
    cleaned = "\n".join(lines).strip()
    return cleaned


def gather_agent_contexts(agent_instances, rtl_code, ppa_text, iteration):
    """Gather optimization contexts from all agents in parallel."""
    contexts = {}
    with ThreadPoolExecutor(max_workers=len(agent_instances)) as executor:
        future_map = {}
        for agent_name, agent_obj in agent_instances.items():
            future = executor.submit(agent_obj.get_optimization_context, rtl_code, ppa_text, iteration)
            future_map[future] = agent_name
        for future in as_completed(future_map):
            agent_name = future_map[future]
            try:
                response = future.result()
            except Exception as err:
                logging.error("Agent %s failed: %s", agent_name, err)
                response = ""
            contexts[agent_name] = response.strip()
    return contexts


def build_final_prompt(
    rtl_code,
    agent_contexts,
    iteration,
    prob_name,
    prev_rtl_code=None,
    prev_ppa_text=None,
    previous_iteration=None,
    current_ppa_text=None,
):
    context_lines = []
    for agent, reply in agent_contexts.items():
        context_lines.append(f"{agent} Agent Suggestions:\n{reply}\n")
    joined_context = "\n".join(context_lines)
    prompt_sections = [
        "You are the RTL optimization coordinator for the ICCD Hardware Design Challenge.",
        "",
        "CRITICAL COMPETITION RULES (Must Follow):",
        "1. NO FUNCTIONAL CHANGES: Output behavior must be identical to original for all valid inputs",
        "2. NO I/O CHANGES: Do not add, remove, or rename any ports",
        "3. PRESERVE MODULE NAMES: Keep exact module names as specified",
        "4. SINGLE FILE: All submodules must be inline in the same output",
        "5. SYNTHESIZABLE ONLY: Use only synthesizable SystemVerilog/Verilog constructs",
        "",
        "OPTIMIZATION GOAL:",
        "Improve Power, Performance, and Area (PPA) through:",
        "- Logic simplification and reduction",
        "- Efficient arithmetic structures",
        "- Clock gating and power optimization (only where beneficial)",
        "- Critical path optimization (only if timing issues exist)",
        "- Resource sharing and area reduction",
        "",
        "IMPORTANT:",
        "- Only apply suggestions that measurably improve PPA",
        "- If design is already optimal, keep it unchanged or make minimal beneficial changes",
        "- Do not add complexity without clear benefit",
        "- Preserve functional equivalence at all costs",
        "- Follow Interface Agent requirements strictly",
        "",
        f"Iteration: {iteration}",
        f"Problem: {prob_name}",
    ]

    if previous_iteration and (prev_rtl_code or prev_ppa_text):
        prompt_sections.append("")
        prompt_sections.append(f"Previous Iteration ({previous_iteration}) Context:")
        if prev_rtl_code:
            prompt_sections.append("Previous RTL:")
            prompt_sections.append(prev_rtl_code.strip())
        if prev_ppa_text:
            prompt_sections.append("Previous PPA Metrics:")
            prompt_sections.append(prev_ppa_text.strip())

    if current_ppa_text:
        prompt_sections.append("")
        prompt_sections.append("Current PPA Metrics:")
        prompt_sections.append(current_ppa_text.strip())

    prompt_sections.append("")
    prompt_sections.append("Current RTL:")
    prompt_sections.append(rtl_code)
    prompt_sections.append("")
    prompt_sections.append("Agent Suggestions:")
    prompt_sections.append(joined_context)
    prompt_sections.append("")
    prompt_sections.append("OUTPUT FORMAT:")
    prompt_sections.append("Return ONLY the complete optimized Verilog/SystemVerilog code.")
    prompt_sections.append("- No comments or explanations")
    prompt_sections.append("- No markdown fences")
    prompt_sections.append("- Plain text module code only")
    prompt_sections.append("- Preserve exact module and port names")
    prompt_sections.append("- Ensure functional equivalence")

    return "\n".join(prompt_sections)


def write_analysis(prob_dir, iteration, agent_contexts, final_prompt_text, file_mgr):
    analysis_dir = os.path.join(prob_dir, "analysis")
    os.makedirs(analysis_dir, exist_ok=True)
    analysis_path = os.path.join(analysis_dir, f"iter_{iteration}_agent_context.json")
    payload = {
        "iteration": iteration,
        "agent_contexts": agent_contexts,
        "final_prompt": final_prompt_text,
    }
    with open(analysis_path, "w", encoding="utf-8") as handle:
        json.dump(payload, handle, indent=2)


def generate_testbench_if_needed(iteration, rtl_code, prob_name, llm_client, prob_dir, file_mgr):
    if iteration != 1:
        return None
    generator = TestbenchGenerator(llm_client)
    module_match = re.search(r"module\s+(\w+)", rtl_code)
    module_name = module_match.group(1) if module_match else prob_name
    testbench_code = generator.generate_testbench(rtl_code, module_name, prob_name)
    testbench_path = os.path.join(prob_dir, f"tb_{prob_name}.v")
    file_mgr.write_verilog(testbench_path, testbench_code)
    return testbench_path


def print_manual_verification_command(output_file, testbench_file):
    if not testbench_file:
        return
    cmd = f"iverilog -o sim.vvp {output_file} {testbench_file} && vvp sim.vvp"
    print("\nRun to verify manually:")
    print(cmd)


def show_history(prob_name):
    prob_dir = os.path.join(".", prob_name)
    tracker = HistoryTracker(prob_dir)
    print(tracker.get_summary())


def show_trends(prob_name):
    prob_dir = os.path.join(".", prob_name)
    tracker = HistoryTracker(prob_dir)
    trends = tracker.get_ppa_trend()
    print("PPA Trends:")
    print(f"  Area: {trends['area']}")
    print(f"  Performance: {trends['performance']}")
    print(f"  Power: {trends['power']}")


def get_output_filename(prob_name):
    """
    Get the optimal output filename for a given problem.
    Uses the mapping dictionary to return meaningful task names.
    Falls back to default naming if not in mapping.
    
    Args:
        prob_name: Problem name (e.g., "prob_7")
    
    Returns:
        Output filename (e.g., "crossbar_switch.sv" for prob_7)
    """
    if prob_name in PROBLEM_TO_TASK_MAPPING:
        return PROBLEM_TO_TASK_MAPPING[prob_name]
    else:
        # Fallback to default naming for unmapped problems
        return f"{prob_name}_optim.v"


def main():
    load_dotenv()

    parser = argparse.ArgumentParser(description="Simple Multi-Agent RTL Optimizer")
    parser.add_argument("--prob", required=True, help="Problem name (e.g., prob_1)")
    parser.add_argument("--focus", help="Focus area (area, performance, power)")
    parser.add_argument("--agents", help="Comma-separated list of specific agents to use")
    parser.add_argument("--verbose", "-v", action="store_true", help="Verbose logging")
    parser.add_argument("--history", action="store_true", help="Show optimization history")
    parser.add_argument("--analyze", action="store_true", help="Show PPA trends")
    parser.add_argument(
        "--single",
        nargs="?",
        const=True,
        default=False,
        type=parse_bool_arg,
        help="Run a single optimization pass without iterations. Accepts 'True' to enable.",
    )
    args = parser.parse_args()

    log_level = logging.DEBUG if args.verbose else logging.INFO
    logging.basicConfig(level=log_level, format="%(asctime)s - %(levelname)s - %(message)s")

    if args.single and (args.history or args.analyze):
        logging.error("--single cannot be combined with --history or --analyze.")
        return

    if args.history:
        show_history(args.prob)
        return

    if args.analyze:
        show_trends(args.prob)
        return

    file_mgr = FileManager()
    prob_dir = os.path.join(".", args.prob)
    base_file = os.path.join(prob_dir, f"{args.prob}.v")
    
    # Get output filename from mapping
    output_filename = get_output_filename(args.prob)
    logging.info("Problem: %s -> Output file: %s", args.prob, output_filename)

    rtl_code = file_mgr.read_verilog(base_file)
    if not rtl_code:
        logging.error("Base RTL file missing or empty: %s", base_file)
        return

    default_model = os.getenv("DEFAULT_MODEL", "anthropic/claude-3.5-sonnet")
    logging.info("Using default model: %s", default_model)
    logging.info("Max output tokens: %d", MAX_OUTPUT_TOKENS)
    llm_client = OpenRouterClient(model=default_model)

    # Create all agent instances
    all_agents = create_agent_instances(default_model)
    
    # Filter agents if specific ones requested
    if args.agents:
        requested = []
        for raw in args.agents.split(","):
            name = raw.strip()
            if not name:
                continue
            if name.lower().endswith("agent"):
                name = name[:-5]
            requested.append(name.capitalize())
        selected_agents = {k: v for k, v in all_agents.items() if k in requested}
        if not selected_agents:
            logging.warning("No matching agents found, using all agents")
            selected_agents = all_agents
    else:
        selected_agents = all_agents

    if args.single:
        current_ppa_text = ""
        single_ppa_path = os.path.join(prob_dir, "ppa.txt")
        if os.path.exists(single_ppa_path):
            try:
                with open(single_ppa_path, "r", encoding="utf-8") as handle:
                    ppa_raw = handle.read().strip()
                if ppa_raw:
                    current_ppa_text = (
                        "Current PPA metrics for the provided RTL (from ppa.txt):\n"
                        f"{ppa_raw}"
                    )
                    logging.info("Loaded current PPA context from ppa.txt")
            except Exception as err:
                logging.warning("Failed to read ppa.txt: %s", err)

        agent_contexts = gather_agent_contexts(
            selected_agents,
            rtl_code,
            current_ppa_text,
            1,
        )

        final_prompt = build_final_prompt(
            rtl_code,
            agent_contexts,
            "single",
            args.prob,
            current_ppa_text=current_ppa_text,
        )
        final_response = llm_client.query(final_prompt, MAX_OUTPUT_TOKENS, 0.4)
        final_code = remove_verilog_comments(extract_code_block(final_response))

        # Get output filename from mapping
        output_filename = get_output_filename(args.prob)
        output_file = os.path.join(prob_dir, output_filename)
        if final_code:
            file_mgr.write_verilog(output_file, final_code)
            logging.info("Generated %s", output_file)
        else:
            logging.error("LLM did not return optimized code.")
            return

        write_analysis(prob_dir, "single", agent_contexts, final_prompt, file_mgr)

        print_manual_verification_command(output_file, None)

        print("\nNext steps:")
        print(f"  1. Review {output_file}")
        if current_ppa_text:
            print("  2. Compare new design against current PPA metrics after synthesis")
        else:
            print("  2. Run synthesis to obtain PPA metrics for comparison")
        return

    iteration = file_mgr.get_iteration_number(prob_dir)
    logging.info("Starting iteration %d for %s", iteration, args.prob)

    previous_iteration = iteration - 1 if iteration > 1 else None
    prev_rtl_code = ""
    if previous_iteration:
        # Get the previous iteration file using the same naming convention
        output_filename = get_output_filename(args.prob)
        base_name = os.path.splitext(output_filename)[0]
        ext = os.path.splitext(output_filename)[1]
        prev_rtl_path = os.path.join(prob_dir, f"{base_name}_iter_{previous_iteration}{ext}")
        prev_rtl_code = file_mgr.read_verilog(prev_rtl_path)

    ppa_analyzer = PPAAnalyzer(llm_client)
    latest_ppa = file_mgr.get_latest_ppa(prob_dir)
    prev_ppa_text = ""
    if latest_ppa:
        metrics = ppa_analyzer.parse_ppa_file(latest_ppa)
        prev_ppa_text = metrics.raw_text or ""

    # Gather contexts from all selected agents in parallel
    agent_contexts = gather_agent_contexts(
        selected_agents,
        rtl_code,
        prev_ppa_text,
        iteration,
    )

    final_prompt = build_final_prompt(
        rtl_code,
        agent_contexts,
        iteration,
        args.prob,
        prev_rtl_code=prev_rtl_code,
        prev_ppa_text=prev_ppa_text,
        previous_iteration=previous_iteration,
    )
    final_response = llm_client.query(final_prompt, MAX_OUTPUT_TOKENS, 0.4)
    final_code = remove_verilog_comments(extract_code_block(final_response))

    # Get output filename from mapping and add iteration suffix
    output_filename = get_output_filename(args.prob)
    # For iterative mode, add iteration number before extension
    base_name = os.path.splitext(output_filename)[0]
    ext = os.path.splitext(output_filename)[1]
    output_file = os.path.join(prob_dir, f"{base_name}_iter_{iteration}{ext}")
    if final_code:
        file_mgr.write_verilog(output_file, final_code)
        logging.info("Generated %s", output_file)
    else:
        logging.error("LLM did not return optimized code.")
        return

    write_analysis(prob_dir, iteration, agent_contexts, final_prompt, file_mgr)

    history_tracker = HistoryTracker(prob_dir)
    history_tracker.add_iteration(
        iteration_num=iteration,
        strategy="simple_multi_agent",
        agents_used=[f"{name}Agent" for name in selected_agents.keys()],
        notes=f"Generated {output_file}",
    )

    testbench_file = generate_testbench_if_needed(iteration, final_code, args.prob, llm_client, prob_dir, file_mgr)

    if VEIRIFICATION_TB_ENABLED and testbench_file:
        generator = TestbenchGenerator(llm_client)
        success, message = generator.compile_and_simulate(output_file, testbench_file, prob_dir)
        if success:
            logging.info("Testbench verification passed.")
        else:
            logging.warning("Testbench verification failed:\n%s", message)
    else:
        logging.info("Testbench verification disabled.")

    print_manual_verification_command(output_file, testbench_file)

    print("\nNext steps:")
    print(f"  1. Review {output_file}")
    if testbench_file:
        print(f"  2. Inspect generated testbench: {testbench_file}")
    print("  3. Update PPA metrics after synthesis")
    print(f"  4. Run next iteration: python optimized_agent_simple.py --prob {args.prob}")


if __name__ == "__main__":
    main()

