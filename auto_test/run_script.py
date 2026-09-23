import sys
import os
import yaml

def run_script(script_path, config_path):
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from core.game_controller import GameController
    from core.action_executor import ActionExecutor
    
    with open(config_path, 'r', encoding='utf-8') as f:
        cfg = yaml.safe_load(f)
    
    gc = GameController(cfg)
    ae = ActionExecutor(gc)
    ae.run(script_path)

if __name__ == "__main__":
    if len(sys.argv) >= 3:
        run_script(sys.argv[1], sys.argv[2])
    else:
        print("Usage: python run_script.py <script_path> <config_path>")
