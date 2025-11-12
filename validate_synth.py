#!/usr/bin/env python3
"""
Synthesizability Validator using Yosys

Validates that a Verilog/SystemVerilog file is synthesizable by running
it through Yosys synthesis. Returns success/failure and any error messages.

Usage:
    python validate_synth.py <verilog_file> [--top MODULE_NAME]
    python validate_synth.py --help
"""

import argparse
import os
import subprocess
import sys
import tempfile


def validate_synthesizability(verilog_file, top_module=None, verbose=False):
    """
    Validate that a Verilog file is synthesizable using Yosys.
    
    Args:
        verilog_file: Path to the Verilog/SystemVerilog file
        top_module: Optional top module name (auto-detected if not provided)
        verbose: Print detailed Yosys output
        
    Returns:
        Tuple of (success: bool, message: str)
    """
    if not os.path.exists(verilog_file):
        return False, f"File not found: {verilog_file}"
    
    # Determine file extension
    file_ext = os.path.splitext(verilog_file)[1].lower()
    if file_ext not in ['.v', '.sv']:
        return False, f"Invalid file extension: {file_ext}. Expected .v or .sv"
    
    # Auto-detect top module if not provided
    if not top_module:
        top_module = extract_top_module(verilog_file)
        if not top_module:
            return False, "Could not auto-detect top module name. Please specify with --top"
    
    # Create Yosys script
    # Use read_verilog -sv for SystemVerilog (compatible with all Yosys versions)
    read_cmd = f"read_verilog -sv {verilog_file}" if file_ext == ".sv" else f"read_verilog {verilog_file}"
    
    yosys_script = f"""
# Read Verilog/SystemVerilog file
{read_cmd}

# Set hierarchy with top module
hierarchy -check -top {top_module}

# Basic synthesis flow
proc
opt

# Check for any errors
check

# Report statistics
stat
"""
    
    # Write script to temporary file
    with tempfile.NamedTemporaryFile(mode='w', suffix='.ys', delete=False) as f:
        script_file = f.name
        f.write(yosys_script)
    
    try:
        # Run Yosys
        cmd = ['yosys', '-s', script_file]
        
        result = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            timeout=60
        )
        
        # Clean up script file
        os.unlink(script_file)
        
        # Check for success
        if result.returncode == 0:
            if verbose:
                print("=== Yosys Output ===")
                print(result.stdout)
                if result.stderr:
                    print("=== Yosys Stderr ===")
                    print(result.stderr)
            
            # Parse statistics from output
            stats = parse_statistics(result.stdout)
            return True, f"Synthesis successful. {stats}"
        else:
            error_msg = parse_errors(result.stdout, result.stderr)
            return False, f"Synthesis failed: {error_msg}"
            
    except FileNotFoundError:
        return False, "Yosys not found. Please install Yosys: sudo apt install yosys"
    except subprocess.TimeoutExpired:
        os.unlink(script_file)
        return False, "Yosys synthesis timed out (>60s). File may be too complex or have infinite loops."
    except Exception as e:
        if os.path.exists(script_file):
            os.unlink(script_file)
        return False, f"Unexpected error: {str(e)}"


def extract_top_module(verilog_file):
    """
    Extract the first module name from a Verilog file.
    
    Args:
        verilog_file: Path to Verilog file
        
    Returns:
        Module name or None
    """
    import re
    
    try:
        with open(verilog_file, 'r') as f:
            content = f.read()
            
        # Remove comments
        content = re.sub(r'//.*', '', content)
        content = re.sub(r'/\*.*?\*/', '', content, flags=re.DOTALL)
        
        # Find first module declaration
        match = re.search(r'\bmodule\s+(\w+)', content)
        if match:
            return match.group(1)
        
        return None
    except Exception:
        return None


def parse_statistics(output):
    """
    Parse key statistics from Yosys output.
    
    Args:
        output: Yosys stdout
        
    Returns:
        Statistics string
    """
    import re
    
    stats = []
    
    # Look for module count
    module_match = re.search(r'Number of modules:\s+(\d+)', output)
    if module_match:
        stats.append(f"{module_match.group(1)} module(s)")
    
    # Look for cell/gate counts
    cells_match = re.search(r'Number of cells:\s+(\d+)', output)
    if cells_match:
        stats.append(f"{cells_match.group(1)} cell(s)")
    
    # Look for wire counts
    wires_match = re.search(r'Number of wires:\s+(\d+)', output)
    if wires_match:
        stats.append(f"{wires_match.group(1)} wire(s)")
    
    return ", ".join(stats) if stats else "See full output for details"


def parse_errors(stdout, stderr):
    """
    Parse error messages from Yosys output.
    
    Args:
        stdout: Yosys stdout
        stderr: Yosys stderr
        
    Returns:
        Formatted error message
    """
    errors = []
    
    # Combine stdout and stderr
    full_output = stdout + "\n" + stderr
    
    # Look for ERROR lines
    for line in full_output.split('\n'):
        if 'ERROR' in line.upper() or 'error' in line:
            errors.append(line.strip())
    
    if errors:
        return "\n".join(errors[:5])  # Return first 5 errors
    
    return "Unknown error. Run with --verbose for details."


def main():
    parser = argparse.ArgumentParser(
        description="Validate Verilog/SystemVerilog synthesizability using Yosys",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  python validate_synth.py design.sv
  python validate_synth.py design.v --top counter
  python validate_synth.py design.sv --verbose
        """
    )
    
    parser.add_argument(
        'verilog_file',
        help='Path to Verilog/SystemVerilog file to validate'
    )
    
    parser.add_argument(
        '--top',
        help='Top module name (auto-detected if not specified)'
    )
    
    parser.add_argument(
        '--verbose', '-v',
        action='store_true',
        help='Print detailed Yosys output'
    )
    
    args = parser.parse_args()
    
    # Validate file
    print(f"Validating synthesizability: {args.verilog_file}")
    if args.top:
        print(f"Top module: {args.top}")
    print()
    
    success, message = validate_synthesizability(
        args.verilog_file,
        top_module=args.top,
        verbose=args.verbose
    )
    
    # Print result
    if success:
        print("✅ SUCCESS: File is synthesizable")
        print(f"   {message}")
        return 0
    else:
        print("❌ FAILED: File is not synthesizable")
        print(f"   {message}")
        return 1


if __name__ == '__main__':
    sys.exit(main())

