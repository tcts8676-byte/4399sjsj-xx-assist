import os
import sys
import time
import yaml
import threading
import tkinter as tk
from tkinter import ttk, scrolledtext
from datetime import datetime
import pyautogui
import pygetwindow as gw

pyautogui.FAILSAFE = True
pyautogui.PAUSE = 0.05

SCRIPTS_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "scripts")
CONFIG_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "config.yaml")

with open(CONFIG_PATH, "r", encoding="utf-8") as f:
    CONFIG = yaml.safe_load(f)


class GameBinder:
    def __init__(self, window):
        self.window = window
        self._title = window.title
        self.running = False

    def activate(self):
        try:
            if self.window.isMinimized:
                self.window.restore()
            self.window.activate()
            time.sleep(0.15)
        except Exception:
            pass

    def region(self):
        return (self.window.left, self.window.top, self.window.width, self.window.height)

    def screenshot(self, save_path=None):
        self.activate()
        r = self.region()
        img = pyautogui.screenshot(region=r)
        if save_path:
            os.makedirs(os.path.dirname(save_path), exist_ok=True)
            img.save(save_path)
        return img

    def click(self, x, y):
        self.activate()
        r = self.region()
        pyautogui.click(r[0] + x, r[1] + y)

    def type_text(self, text):
        if text.isascii():
            pyautogui.typewrite(text, interval=0.03)
        else:
            import pyperclip
            pyperclip.copy(text)
            pyautogui.hotkey("ctrl", "v")
            time.sleep(0.1)

    def hotkey(self, *keys):
        pyautogui.hotkey(*keys)

    def press(self, key):
        pyautogui.press(key)

    def mouse_pos(self):
        pos = pyautogui.position()
        r = self.region()
        return (pos[0] - r[0], pos[1] - r[1])

    def is_alive(self):
        try:
            wins = gw.getWindowsWithTitle(self._title)
            for w in wins:
                if w._hWnd == self.window._hWnd:
                    self.window = w
                    return True
        except Exception:
            pass
        return False

    def execute_script(self, script: dict, log_callback=None):
        name = script.get("name", "unnamed")
        steps = script.get("steps", [])
        self.running = True
        for i, step in enumerate(steps):
            if not self.running:
                if log_callback:
                    log_callback(f"[{name}] 已停止")
                break
            step_name = step.get("name", f"step_{i+1}")
            if log_callback:
                log_callback(f"[{name}] {i+1}/{len(steps)} {step_name}")
            try:
                action = step["action"]
                if action == "click":
                    self.click(step["x"], step["y"])
                elif action == "type":
                    if step.get("clear"):
                        self.hotkey("ctrl", "a")
                        time.sleep(0.05)
                    self.type_text(step.get("value", ""))
                elif action == "hotkey":
                    keys = step["keys"]
                    if isinstance(keys, str):
                        keys = keys.split("+")
                    self.hotkey(*keys)
                elif action == "press":
                    self.press(step["key"])
                elif action == "wait":
                    time.sleep(step["seconds"])
                elif action == "wait_for_image":
                    self._wait_for_image(step, log_callback)
                elif action == "click_image":
                    self._click_image(step, log_callback)
                elif action == "screenshot":
                    ts = datetime.now().strftime("%Y%m%d_%H%M%S")
                    path = os.path.join(SCRIPTS_DIR, "..", "screenshots",
                                        f"{step.get('name', ts)}.png")
                    self.screenshot(save_path=path)
                    if log_callback:
                        log_callback(f"截图保存: {path}")
                elif action == "loop":
                    count = step.get("count", 1)
                    for li in range(count):
                        if not self.running:
                            break
                        for sub in step.get("steps", []):
                            if not self.running:
                                break
                            self._exec_single(sub, log_callback)
                elif action == "if_image":
                    timeout = step.get("check_timeout", 3)
                    result = self._try_image(step["image"], timeout,
                                             step.get("threshold"))
                    if result and "then" in step:
                        self._exec_single(step["then"], log_callback)
                    elif not result and "else" in step:
                        self._exec_single(step["else"], log_callback)
                delay = step.get("delay", CONFIG["actions"].get("step_delay", 1.0))
                if delay > 0 and action != "wait":
                    time.sleep(delay)
            except Exception as e:
                if log_callback:
                    log_callback(f"[{name}] 步骤失败: {step_name} - {e}")
                if not step.get("continue_on_error", False):
                    self.running = False
                    break
        self.running = False

    def _exec_single(self, step, log_callback=None):
        action = step["action"]
        if action == "click":
            self.click(step["x"], step["y"])
        elif action == "type":
            if step.get("clear"):
                self.hotkey("ctrl", "a")
                time.sleep(0.05)
            self.type_text(step.get("value", ""))
        elif action == "hotkey":
            keys = step["keys"]
            if isinstance(keys, str):
                keys = keys.split("+")
            self.hotkey(*keys)
        elif action == "press":
            self.press(step["key"])
        elif action == "wait":
            time.sleep(step["seconds"])
        elif action == "click_image":
            self._click_image(step, log_callback)
        delay = step.get("delay", 1.0)
        if delay > 0 and action != "wait":
            time.sleep(delay)

    def _try_image(self, template_name, timeout=10, threshold=None):
        if threshold is None:
            threshold = CONFIG["screenshots"].get("match_threshold", 0.8)
        ref_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                               CONFIG["screenshots"]["reference_dir"])
        template_path = os.path.join(ref_dir, template_name)
        if not os.path.exists(template_path):
            return None
        import cv2
        import numpy as np
        start = time.time()
        while time.time() - start < timeout:
            img = self.screenshot()
            screen = np.array(img)
            screen_cv = cv2.cvtColor(screen, cv2.COLOR_RGB2BGR)
            tpl = cv2.imread(template_path, cv2.IMREAD_COLOR)
            if tpl is None:
                return None
            result = cv2.matchTemplate(screen_cv, tpl, cv2.TM_CCOEFF_NORMED)
            _, max_val, _, max_loc = cv2.minMaxLoc(result)
            if max_val >= threshold:
                h, w = tpl.shape[:2]
                return {"x": max_loc[0] + w // 2, "y": max_loc[1] + h // 2, "score": max_val}
            time.sleep(0.5)
        return None

    def _wait_for_image(self, step, log_callback=None):
        result = self._try_image(step["image"], step.get("timeout", 30),
                                 step.get("threshold"))
        if result is None:
            raise TimeoutError(f"图片未匹配: {step['image']}")
        return result

    def _click_image(self, step, log_callback=None):
        result = self._try_image(step["image"], step.get("timeout", 30),
                                 step.get("threshold"))
        if result:
            self.click(result["x"], result["y"])
        else:
            raise TimeoutError(f"图片未匹配，无法点击: {step['image']}")


class Sidebar:
    BG = "#1a1a2e"
    BTN_BG = "#16213e"
    ACCENT = "#ffd76a"
    TEXT = "#e0e0e0"
    GREEN = "#53d769"
    RED = "#ff6b6b"

    def __init__(self, binder: GameBinder):
        self.binder = binder
        self.thread = None
        self.task_name = ""
        self.root = tk.Toplevel()
        self.root.title(f"挂机 - {binder.window.title[:20]}")
        self.root.configure(bg=self.BG)
        self.root.attributes("-topmost", True)
        self.root.resizable(False, False)
        self.SIDEBAR_W = 130
        self._position()
        self._build()
        self.root.protocol("WM_DELETE_WINDOW", self._on_close)

    def _position(self):
        gw = self.binder.window
        x = gw.left + gw.width + 2
        y = gw.top
        h = min(gw.height, 600)
        self.root.geometry(f"{self.SIDEBAR_W}x{h}+{x}+{y}")

    def _build(self):
        tk.Label(self.root, text="自动挂机", bg=self.BG, fg=self.ACCENT,
                 font=("Microsoft YaHei", 11, "bold")).pack(pady=(8, 4))

        tk.Label(self.root, text=f"[{self.binder.window.title[:16]}]", bg=self.BG,
                 fg="#666", font=("Consolas", 7)).pack()

        sep = tk.Frame(self.root, bg="#333", height=1)
        sep.pack(fill=tk.X, padx=8, pady=6)

        btns = [
            ("截图", self._screenshot, "#2a4a6b"),
            ("取坐标", self._get_coords, "#2a4a6b"),
            ("---", None, None),
            ("自动日常", lambda: self._run("auto_daily.yaml"), "#0e5a3a"),
            ("天命兽", lambda: self._run("auto_destiny_beast.yaml"), "#0e5a3a"),
            ("战魂殿", lambda: self._run("auto_war_soul.yaml"), "#0e5a3a"),
            ("远航", lambda: self._run("auto_voyage.yaml"), "#0e5a3a"),
            ("---", None, None),
            ("停止", self._stop, "#5a1a1a"),
        ]
        for text, cmd, color in btns:
            if text == "---":
                tk.Frame(self.root, bg="#333", height=1).pack(fill=tk.X, padx=8, pady=4)
                continue
            b = tk.Button(self.root, text=text, bg=color or self.BTN_BG, fg=self.TEXT,
                          activebackground="#333", activeforeground=self.ACCENT,
                          font=("Microsoft YaHei", 9, "bold"), bd=0, padx=6, pady=4,
                          cursor="hand2", command=cmd)
            b.pack(fill=tk.X, padx=10, pady=2)

        # 状态栏
        status_frame = tk.Frame(self.root, bg="#0f3460")
        status_frame.pack(fill=tk.X, side=tk.BOTTOM)

        self.status_var = tk.StringVar(value="就绪")
        tk.Label(status_frame, textvariable=self.status_var, bg="#0f3460", fg=self.GREEN,
                 font=("Consolas", 8), anchor="w").pack(fill=tk.X, padx=4, pady=(2, 0))

        self.task_var = tk.StringVar(value="暂无执行")
        tk.Label(status_frame, textvariable=self.task_var, bg="#0f3460", fg="#aaddff",
                 font=("Consolas", 7), anchor="w").pack(fill=tk.X, padx=4, pady=(0, 2))

        # 日志区
        log_frame = tk.Frame(self.root, bg="#0a0a1a")
        log_frame.pack(fill=tk.BOTH, expand=True, padx=8, pady=(4, 2))
        self.log_text = tk.Text(log_frame, bg="#0a0a1a", fg="#00ff88",
                                font=("Consolas", 7), state="disabled", wrap=tk.WORD,
                                insertbackground="#00ff88", height=4)
        self.log_text.pack(fill=tk.BOTH, expand=True)

    def _log(self, msg):
        def _do():
            self.log_text.configure(state="normal")
            ts = datetime.now().strftime("%H:%M:%S")
            self.log_text.insert(tk.END, f"[{ts}] {msg}\n")
            self.log_text.see(tk.END)
            self.log_text.configure(state="disabled")
        self.root.after(0, _do)

    def _set_status(self, msg):
        self.root.after(0, lambda: self.status_var.set(msg))

    def _set_task(self, name):
        self.task_var.set(name)
        self.task_name = name

    def _screenshot(self):
        ts = datetime.now().strftime("%Y%m%d_%H%M%S")
        path = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                            "screenshots", f"shot_{ts}.png")
        self.binder.screenshot(save_path=path)
        self._log(f"截图: {os.path.basename(path)}")

    def _get_coords(self):
        try:
            x, y = self.binder.mouse_pos()
            self._log(f"坐标: x={x}, y={y}")
        except Exception as e:
            self._log(f"取坐标失败: {e}")

    def _run(self, filename):
        if self.binder.running:
            self._log("停止当前任务...")
            self.binder.running = False
            if self.thread and self.thread.is_alive():
                self.thread.join(timeout=5)
            self.binder.running = True
        filepath = os.path.join(SCRIPTS_DIR, filename)
        if not os.path.exists(filepath):
            self._log(f"脚本不存在: {filename}")
            return
        with open(filepath, "r", encoding="utf-8") as f:
            script = yaml.safe_load(f)
        label = filename.replace("auto_", "").replace(".yaml", "")
        self._set_status(f"执行中")
        self._set_task(label)
        self._log(f"开始: {label}")
        self.thread = threading.Thread(
            target=self._run_thread, args=(script, label), daemon=True)
        self.thread.start()

    def _run_thread(self, script, label):
        try:
            self.binder.execute_script(script, log_callback=self._log)
            if self.binder.running:
                self._log(f"完成: {label}")
                self._set_status("完成")
                self._set_task("暂无执行")
            else:
                self._log(f"已停止: {label}")
                self._set_status("已停止")
                self._set_task("暂无执行")
        except Exception as e:
            self._log(f"出错: {e}")
            self._set_status("出错")
            self._set_task("暂无执行")

    def _stop(self):
        self.binder.running = False
        self._log("已停止")
        self._set_status("已停止")
        self._set_task("暂无执行")

    def _on_close(self):
        self.binder.running = False
        self.root.destroy()
        _active_sides.pop(self.binder.window._hWnd, None)

    def update_position(self):
        try:
            if self.binder.is_alive():
                gw = self.binder.window
                x = gw.left + gw.width + 2
                y = gw.top
                h = min(gw.height, 600)
                self.root.geometry(f"{self.SIDEBAR_W}x{h}+{x}+{y}")
        except Exception:
            pass


_active_sides = {}
_game_hwnds = set()


def _find_game_windows():
    results = []
    seen = set()
    title_prefix = CONFIG["game"]["window_title"]
    try:
        for w in gw.getWindowsWithTitle(title_prefix):
            if w._hWnd in seen or w._hWnd in _game_hwnds:
                continue
            if w.width < 400 or w.height < 300:
                continue
            if w.left < -1000 or w.top < -1000:
                continue
            seen.add(w._hWnd)
            results.append(w)
    except Exception:
        pass
    return results


def _monitor_tick():
    new_wins = _find_game_windows()
    for w in new_wins:
        _game_hwnds.add(w._hWnd)
        binder = GameBinder(w)
        side = Sidebar(binder)
        _active_sides[w._hWnd] = side
    for hwnd, side in list(_active_sides.items()):
        if side.root.winfo_exists():
            side.update_position()
    root.after(1500, _monitor_tick)


root = tk.Tk()
root.withdraw()
root.title("Monitor")
root.after(1000, _monitor_tick)

if __name__ == "__main__":
    root.mainloop()
