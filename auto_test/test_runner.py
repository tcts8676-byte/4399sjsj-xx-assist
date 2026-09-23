import os
import sys
import yaml
import logging
import glob
from datetime import datetime
from core import GameController, ImageMatcher, ActionExecutor

logger = logging.getLogger("test_runner")


class TestRunner:
    def __init__(self, config_path: str = None):
        if config_path is None:
            config_path = os.path.join(os.path.dirname(__file__), "config.yaml")
        with open(config_path, "r", encoding="utf-8") as f:
            self.config = yaml.safe_load(f)
        self._setup_logging()
        self.controller = GameController(self.config)
        self.matcher = ImageMatcher(self.config)
        self.executor = ActionExecutor(self.controller, self.matcher, self.config)
        self.results = []

    def _setup_logging(self):
        log_cfg = self.config.get("logging", {})
        log_dir = os.path.join(os.path.dirname(__file__), log_cfg.get("dir", "logs"))
        os.makedirs(log_dir, exist_ok=True)
        log_file = os.path.join(log_dir, f"run_{datetime.now():%Y%m%d_%H%M%S}.log")
        level = getattr(logging, log_cfg.get("level", "INFO").upper(), logging.INFO)
        logging.basicConfig(
            level=level,
            format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
            handlers=[
                logging.FileHandler(log_file, encoding="utf-8"),
                logging.StreamHandler(sys.stdout),
            ],
        )
        logger.info("Log file: %s", log_file)

    def load_script(self, script_path: str) -> dict:
        with open(script_path, "r", encoding="utf-8") as f:
            return yaml.safe_load(f)

    def run_script(self, script_path: str) -> dict:
        script = self.load_script(script_path)
        logger.info("Loading script: %s", script_path)
        result = self.executor.execute_script(script)
        self.results.append(result)
        return result

    def run_all(self, tests_dir: str = None) -> list:
        if tests_dir is None:
            tests_dir = os.path.join(os.path.dirname(__file__), "tests")
        files = sorted(glob.glob(os.path.join(tests_dir, "*.yaml")))
        if not files:
            logger.warning("No test scripts found in %s", tests_dir)
            return []
        logger.info("Found %d test scripts", len(files))
        for f in files:
            self.run_script(f)
        return self.results

    def run_by_name(self, name: str, tests_dir: str = None) -> dict | None:
        if tests_dir is None:
            tests_dir = os.path.join(os.path.dirname(__file__), "tests")
        for f in sorted(glob.glob(os.path.join(tests_dir, "*.yaml"))):
            script = self.load_script(f)
            if script.get("name") == name:
                return self.run_script(f)
        logger.error("Test not found: %s", name)
        return None

    def start_game(self):
        self.controller.launch()

    def stop_game(self):
        self.controller.close()

    def report(self) -> str:
        lines = ["=" * 50, "TEST REPORT", "=" * 50]
        total = len(self.results)
        passed = sum(1 for r in self.results if r["passed"])
        failed = total - passed
        for r in self.results:
            status = "PASS" if r["passed"] else "FAIL"
            lines.append(f"  [{status}] {r['name']}")
            for s in r["steps"]:
                s_status = "ok" if s["status"] == "passed" else "FAIL"
                lines.append(f"    - {s['name']}: {s_status}")
        lines.append("-" * 50)
        lines.append(f"Total: {total} | Passed: {passed} | Failed: {failed}")
        lines.append("=" * 50)
        report_text = "\n".join(lines)
        logger.info("\n%s", report_text)
        return report_text

    def save_report(self, path: str = None):
        if path is None:
            report_dir = os.path.join(os.path.dirname(__file__), "logs")
            os.makedirs(report_dir, exist_ok=True)
            path = os.path.join(report_dir, f"report_{datetime.now():%Y%m%d_%H%M%S}.txt")
        with open(path, "w", encoding="utf-8") as f:
            f.write(self.report())
        logger.info("Report saved: %s", path)
        return path
