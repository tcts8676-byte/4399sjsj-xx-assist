import os
import time
import random
import subprocess
import logging
import pyautogui
import pygetwindow as gw

logger = logging.getLogger(__name__)


class GameController:
    def __init__(self, config: dict):
        self.config = config
        game_cfg = config["game"]
        auto_test_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
        self.bat_path = os.path.abspath(os.path.join(auto_test_dir, game_cfg["launcher_bat"]))
        self.ps1_path = os.path.join(os.path.dirname(self.bat_path), "launcher.ps1")
        self.window_title = game_cfg["window_title"]
        self.window_size = tuple(game_cfg["window_size"])
        self.window_pos = tuple(game_cfg["window_pos"])
        self.launch_wait = game_cfg.get("launch_wait", 15)
        self.process = None
        self._window = None
        self.port = random.randint(9100, 9999)
        pyautogui.FAILSAFE = True
        pyautogui.PAUSE = 0.1

    def launch(self, port: int = None):
        if port is None:
            port = self.port
        self.port = port
        logger.info("Launching game on port %d", port)
        self.process = subprocess.Popen(
            ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass",
             "-File", self.ps1_path, "-Port", str(port)],
            cwd=os.path.dirname(self.bat_path),
            creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0
        )
        self._wait_for_window()

    def _wait_for_window(self, timeout: int = 30):
        start = time.time()
        while time.time() - start < timeout:
            self._find_window()
            if self._window:
                logger.info("Game window found: %s", self._window.title)
                return True
            time.sleep(0.5)
        logger.warning("Game window not found within %ds", timeout)
        return False

    def _find_window(self):
        try:
            windows = gw.getWindowsWithTitle(self.window_title)
            if windows:
                self._window = windows[0]
                return
        except Exception:
            pass
        self._window = None

    def _ensure_window(self):
        if self._window is None:
            self._find_window()
        if self._window is None:
            raise RuntimeError(f"Game window '{self.window_title}' not found")

    def focus(self):
        self._ensure_window()
        try:
            if self._window.isMinimized:
                self._window.restore()
            self._window.activate()
            time.sleep(0.3)
        except Exception as e:
            logger.warning("Failed to focus window: %s", e)

    def screenshot(self, save_path: str = None) -> str:
        self._ensure_window()
        self.focus()
        region = self._get_window_region()
        img = pyautogui.screenshot(region=region)
        if save_path:
            os.makedirs(os.path.dirname(save_path), exist_ok=True)
            img.save(save_path)
            logger.info("Screenshot saved: %s", save_path)
        return img

    def screenshot_full(self, save_path: str = None):
        img = pyautogui.screenshot()
        if save_path:
            os.makedirs(os.path.dirname(save_path), exist_ok=True)
            img.save(save_path)
        return img

    def _get_window_region(self):
        self._ensure_window()
        left = self._window.left
        top = self._window.top
        width = self._window.width
        height = self._window.height
        return (left, top, width, height)

    def click(self, x: int, y: int, clicks: int = 1, interval: float = 0.1):
        self._ensure_window()
        self.focus()
        region = self._get_window_region()
        abs_x = region[0] + x
        abs_y = region[1] + y
        logger.info("Click at (%d, %d) -> screen (%d, %d)", x, y, abs_x, abs_y)
        pyautogui.click(abs_x, abs_y, clicks=clicks, interval=interval)

    def double_click(self, x: int, y: int):
        self.click(x, y, clicks=2, interval=0.05)

    def right_click(self, x: int, y: int):
        self._ensure_window()
        self.focus()
        region = self._get_window_region()
        abs_x = region[0] + x
        abs_y = region[1] + y
        pyautogui.rightClick(abs_x, abs_y)

    def type_text(self, text: str, interval: float = None):
        delay = interval if interval is not None else self.config["actions"].get("type_delay", 0.05)
        pyautogui.typewrite(text, interval=delay) if text.isascii() else self._type_unicode(text)

    def _type_unicode(self, text: str):
        import pyperclip
        pyperclip.copy(text)
        pyautogui.hotkey("ctrl", "v")
        time.sleep(0.1)

    def hotkey(self, *keys):
        pyautogui.hotkey(*keys)

    def press(self, key: str):
        pyautogui.press(key)

    def move(self, x: int, y: int, duration: float = 0.3):
        self._ensure_window()
        self.focus()
        region = self._get_window_region()
        abs_x = region[0] + x
        abs_y = region[1] + y
        pyautogui.moveTo(abs_x, abs_y, duration=duration)

    def drag(self, x1: int, y1: int, x2: int, y2: int, duration: float = 0.5, button: str = "left"):
        self._ensure_window()
        self.focus()
        region = self._get_window_region()
        pyautogui.moveTo(region[0] + x1, region[1] + y1)
        pyautogui.drag(
            x2 - x1, y2 - y1,
            duration=duration, button=button
        )

    def scroll(self, x: int, y: int, amount: int):
        self._ensure_window()
        self.focus()
        region = self._get_window_region()
        pyautogui.scroll(amount, region[0] + x, region[1] + y)

    def wait(self, seconds: float):
        time.sleep(seconds)

    def is_running(self) -> bool:
        if self.process and self.process.poll() is not None:
            return False
        self._find_window()
        return self._window is not None

    def close(self):
        if self.process:
            try:
                self.process.terminate()
            except Exception:
                pass
        if self._window:
            try:
                self._window.close()
            except Exception:
                pass

    def get_mouse_position(self) -> tuple:
        pos = pyautogui.position()
        self._ensure_window()
        region = self._get_window_region()
        return (pos[0] - region[0], pos[1] - region[1])
