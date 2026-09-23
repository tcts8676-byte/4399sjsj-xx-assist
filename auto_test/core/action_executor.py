import os
import time
import logging
from datetime import datetime

logger = logging.getLogger(__name__)


class ActionExecutor:
    def __init__(self, controller, matcher, config: dict):
        self.controller = controller
        self.matcher = matcher
        self.config = config
        self.actions_cfg = config["actions"]
        self.screenshot_dir = os.path.abspath(
            os.path.join(os.path.dirname(__file__), config["screenshots"]["dir"])
        )
        self.running_flag = None

    def _should_stop(self) -> bool:
        if self.running_flag and not self.running_flag():
            return True
        return False

    def execute_script(self, script: dict) -> dict:
        name = script.get("name", "unnamed")
        steps = script.get("steps", [])
        logger.info("=== Executing test: %s (%d steps) ===", name, len(steps))
        results = {"name": name, "steps": [], "passed": True, "start_time": datetime.now().isoformat()}
        for i, step in enumerate(steps):
            if self._should_stop():
                logger.info("Stopped by user")
                results["steps"].append({"name": "stopped", "status": "stopped"})
                results["passed"] = False
                break
            step_name = step.get("name", f"step_{i+1}")
            logger.info("[%d/%d] %s", i + 1, len(steps), step_name)
            try:
                self._execute_step(step)
                results["steps"].append({"name": step_name, "status": "passed"})
                delay = step.get("delay", self.actions_cfg.get("step_delay", 1.0))
                if delay > 0:
                    time.sleep(delay)
            except Exception as e:
                logger.error("Step '%s' failed: %s", step_name, e)
                results["steps"].append({"name": step_name, "status": "failed", "error": str(e)})
                results["passed"] = False
                if not step.get("continue_on_error", False):
                    break
        results["end_time"] = datetime.now().isoformat()
        logger.info("=== Test '%s' finished: %s ===", name, "PASSED" if results["passed"] else "FAILED")
        return results

    def _execute_step(self, step: dict):
        action = step["action"]
        handler = {
            "click": self._act_click,
            "double_click": self._act_double_click,
            "right_click": self._act_right_click,
            "type": self._act_type,
            "hotkey": self._act_hotkey,
            "press": self._act_press,
            "wait": self._act_wait,
            "wait_for_image": self._act_wait_for_image,
            "click_image": self._act_click_image,
            "screenshot": self._act_screenshot,
            "move": self._act_move,
            "drag": self._act_drag,
            "scroll": self._act_scroll,
            "if_image": self._act_if_image,
            "loop": self._act_loop,
        }.get(action)
        if handler is None:
            raise ValueError(f"Unknown action: {action}")
        handler(step)

    def _act_click(self, step: dict):
        x, y = step["x"], step["y"]
        self.controller.click(x, y)

    def _act_double_click(self, step: dict):
        self.controller.double_click(step["x"], step["y"])

    def _act_right_click(self, step: dict):
        self.controller.right_click(step["x"], step["y"])

    def _act_type(self, step: dict):
        text = step.get("value", "")
        clear = step.get("clear", False)
        if clear:
            self.controller.hotkey("ctrl", "a")
            time.sleep(0.05)
        self.controller.type_text(text)

    def _act_hotkey(self, step: dict):
        keys = step["keys"]
        if isinstance(keys, str):
            keys = keys.split("+")
        self.controller.hotkey(*keys)

    def _act_press(self, step: dict):
        self.controller.press(step["key"])

    def _act_wait(self, step: dict):
        time.sleep(step["seconds"])

    def _act_wait_for_image(self, step: dict):
        timeout = step.get("timeout", self.actions_cfg.get("default_timeout", 30))
        result = self.matcher.wait_for_image(
            self.controller, step["image"], timeout=timeout,
            threshold=step.get("threshold")
        )
        if result is None:
            raise TimeoutError(f"Image '{step['image']}' not found within {timeout}s")

    def _act_click_image(self, step: dict):
        timeout = step.get("timeout", self.actions_cfg.get("default_timeout", 30))
        success = self.matcher.click_image(
            self.controller, step["image"], timeout=timeout,
            threshold=step.get("threshold")
        )
        if not success:
            raise TimeoutError(f"Image '{step['image']}' not found, cannot click")

    def _act_screenshot(self, step: dict):
        name = step.get("name", f"screenshot_{int(time.time())}")
        path = os.path.join(self.screenshot_dir, f"{name}.png")
        self.controller.screenshot(save_path=path)

    def _act_move(self, step: dict):
        self.controller.move(step["x"], step["y"], duration=step.get("duration", 0.3))

    def _act_drag(self, step: dict):
        self.controller.drag(
            step["x1"], step["y1"], step["x2"], step["y2"],
            duration=step.get("duration", 0.5),
            button=step.get("button", "left")
        )

    def _act_scroll(self, step: dict):
        self.controller.scroll(step["x"], step["y"], step["amount"])

    def _act_if_image(self, step: dict):
        timeout = step.get("check_timeout", 3)
        result = self.matcher.wait_for_image(
            self.controller, step["image"], timeout=timeout,
            threshold=step.get("threshold")
        )
        if result and "then" in step:
            self._execute_step(step["then"])
        elif not result and "else" in step:
            self._execute_step(step["else"])

    def _act_loop(self, step: dict):
        count = step.get("count", 1)
        sub_steps = step.get("steps", [])
        for i in range(count):
            if self._should_stop():
                break
            logger.info("Loop %d/%d", i + 1, count)
            for sub in sub_steps:
                if self._should_stop():
                    break
                self._execute_step(sub)
