#!/usr/bin/env python3
"""
Script per testare modem EXCGSM01 con un range di password.
Esegue test_modem.ps1 in loop per ogni password nel range specificato.
"""

import subprocess
import argparse
import sys
import time
from pathlib import Path
from datetime import datetime


def run_modem_test(password, port="COM8", baud_rate="115200", script_path="test_modem.ps1", verbose=False):
    """Esegue test_modem.ps1 con una specifica password."""
    
    ps_command = [
        "powershell.exe",
        "-NoProfile",
        "-ExecutionPolicy", "Bypass",
        "-File", str(script_path),
        "-PortName", port,
        "-BaudRate", baud_rate,
        "-Password", str(password)
    ]
    
    try:
        result = subprocess.run(
            ps_command,
            capture_output=True,
            text=True,
            timeout=25
        )
        
        output = result.stdout + result.stderr
        
        # Controlla sia il return code che l'output per "ERRORE"
        success = result.returncode == 0 and "ERRORE" not in output
        
        if verbose and output:
            print(output)
        
        return success, output
            
    except subprocess.TimeoutExpired:
        return False, "TIMEOUT"
    except Exception as e:
        return False, str(e)


def main():
    parser = argparse.ArgumentParser(
        description="Test modem EXCGSM01 con range di password",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Esempi:
  python test_modem.py --start 0000 --end 9999
  python test_modem.py --start 1234 --end 1250 --port COM8 --baud 115200
        """
    )
    
    parser.add_argument(
        "--start",
        type=str,
        required=True,
        help="Password iniziale (es: 0000)"
    )
    parser.add_argument(
        "--end",
        type=str,
        required=True,
        help="Password finale (es: 9999)"
    )
    parser.add_argument(
        "--port",
        type=str,
        default="COM8",
        help="Porta seriale (default: COM8)"
    )
    parser.add_argument(
        "--baud",
        type=int,
        default=115200,
        help="Baud rate (default: 115200)"
    )
    parser.add_argument(
        "--script",
        type=str,
        default="test_modem.ps1",
        help="Path allo script PowerShell (default: test_modem.ps1)"
    )
    parser.add_argument(
        "--delay",
        type=float,
        default=0.5,
        help="Delay in secondi tra i test (default: 0.5)"
    )
    parser.add_argument(
        "--verbose",
        action="store_true",
        help="Mostra output dettagliato di ogni test"
    )
    parser.add_argument(
        "--stop-on-success",
        action="store_true",
        help="Ferma il test quando trova la password corretta"
    )
    
    args = parser.parse_args()
    
    # Validazione script
    script_path = Path(args.script)
    if not script_path.exists():
        print(f"ERRORE: Script non trovato: {args.script}")
        sys.exit(1)
    
    # Parsing password (supporta sia numeriche che custom, anche rovesciate)
    try:
        start = int(args.start)
        end = int(args.end)
        
        # Se start > end, inverte l'ordine
        if start > end:
            passwords = [f"{i:04d}" for i in range(start, end - 1, -1)]
        else:
            passwords = [f"{i:04d}" for i in range(start, end + 1)]
    except ValueError:
        # Se non sono numeri, tratta come lista di password custom
        print("NOTA: Start/End non sono numerici, verranno trattati come valori singoli")
        passwords = [args.start, args.end]
    
    total = len(passwords)
    success_count = 0
    failed_count = 0
    
    print(f"\n{'='*70}")
    print(f"INIZIO TEST MODEM - BRUTE FORCE PASSWORD")
    print(f"{'='*70}")
    print(f"Range: {args.start} -> {args.end} | Password totali: {total}")
    print(f"Porta: {args.port} | Baud: {args.baud} | Delay: {args.delay}s")
    print(f"{'='*70}\n")
    
    start_time = time.time()
    
    for idx, password in enumerate(passwords, 1):
        success, output = run_modem_test(
            password,
            port=args.port,
            baud_rate=str(args.baud),
            script_path=str(script_path),
            verbose=args.verbose
        )
        
        status = "✓ OK" if success else "✗ FAIL"
        print(f"[{idx:5d}/{total}] pwd={password} {status}")
        
        if success:
            success_count += 1
            print(f"\n{'*'*70}")
            print(f">>> PASSWORD CORRETTA TROVATA: {password} <<<")
            print(f"{'*'*70}\n")
            if args.stop_on_success:
                break
        else:
            failed_count += 1
        
        # Delay tra i test (tranne l'ultimo)
        if idx < total:
            time.sleep(args.delay)
    
    elapsed = time.time() - start_time
    
    print(f"\n{'='*70}")
    print(f"RISULTATI: {success_count} OK | {failed_count} FAIL | Tempo totale: {elapsed:.1f}s")
    print(f"{'='*70}\n")
    
    sys.exit(0 if success_count > 0 else 1)


if __name__ == "__main__":
    main()
    