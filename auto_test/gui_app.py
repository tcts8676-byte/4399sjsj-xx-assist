import os
import sys
import time
import random
import yaml
import threading
import subprocess
import tkinter as tk
from tkinter import ttk, scrolledtext, messagebox
from datetime import datetime

sys.path.insert(0, os.path.dirname(__file__))
from core import GameController, ImageMatcher, ActionExecutor


class LogHandler:
    def __init__(self, widget):
        self.widget = widget

    def write(self, msg):
        if msg.strip():
            self.widget.after(0, self._append, msg)

    def _append(self, msg):
        self.widget.configure(state="normal")
        timestamp = datetime.now().strftime("%H:%M:%S")
        self.widget.insert(tk.END, f"[{timestamp}] {msg}\n")
        self.widget.see(tk.END)
        self.widget.configure(state="disabled")

    def flush(self):
        pass


class GameInstance:
    def __init__(self, instance_id, config):
        self.instance_id = instance_id
        self.config = config
        self.port = random.randint(9100, 9999)
        self.process = None
        self.controller = GameController(config)
        self.matcher = ImageMatcher(config)
        self.executor = ActionExecutor(self.controller, self.matcher, config)
        self.running = False
        auto_test_dir = os.path.dirname(os.path.abspath(__file__))
        self.bat_path = os.path.abspath(
            os.path.join(auto_test_dir, config["game"]["launcher_bat"])
        )

    def launch(self):
        ps1_path = os.path.join(os.path.dirname(self.bat_path), "launcher.ps1")
        cmd = [
            "powershell", "-NoProfile", "-ExecutionPolicy", "Bypass",
            "-File", ps1_path, "-Port", str(self.port)
        ]
        self.process = subprocess.Popen(
            cmd, cwd=os.path.dirname(self.bat_path),
            creationflags=subprocess.CREATE_NO_WINDOW if sys.platform == "win32" else 0
        )
        time.sleep(3)
        self.controller._find_window()
        return self.controller._window is not None

    def close(self):
        if self.process:
            try:
                self.process.terminate()
            except Exception:
                pass
        if self.controller._window:
            try:
                self.controller._window.close()
            except Exception:
                pass


class AutoGameApp:
    SCRIPTS_DIR = os.path.join(os.path.dirname(__file__), "scripts")
    CONFIG_PATH = os.path.join(os.path.dirname(__file__), "config.yaml")

    def __init__(self):
        with open(self.CONFIG_PATH, "r", encoding="utf-8") as f:
            self.config = yaml.safe_load(f)
        self.instances = {}
        self.instance_counter = 0
        self.current_instance = None
        self._build_ui()

    def _build_ui(self):
        self.root = tk.Tk()
        self.root.title("神将世界 - 自动挂机工具")
        self.root.geometry("750x560")
        self.root.resizable(False, False)
        self.root.configure(bg="#1a1a2e")
        self.root.protocol("WM_DELETE_WINDOW", self._on_close)

        style = ttk.Style()
        style.theme_use("clam")
        style.configure("Title.TLabel", background="#1a1a2e", foreground="#e0e0e0",
                         font=("Microsoft YaHei", 16, "bold"))
        style.configure("Game.TButton", font=("Microsoft YaHei", 10), padding=6)
        style.configure("Action.TButton", font=("Microsoft YaHei", 11, "bold"), padding=10)
        style.configure("Small.TButton", font=("Microsoft YaHei", 9), padding=4)
        style.configure("Stop.TButton", font=("Microsoft YaHei", 10, "bold"), padding=6)
        style.configure("Status.TLabel", background="#0f3460", foreground="#53d769",
                         font=("Microsoft YaHei", 9))
        style.configure("Instance.TButton", font=("Microsoft YaHei", 9), padding=3)

        title = ttk.Label(self.root, text="神将世界 自动挂机", style="Title.TLabel")
        title.pack(pady=(8, 3))

        top_frame = tk.Frame(self.root, bg="#1a1a2e")
        top_frame.pack(fill=tk.X, padx=10, pady=3)

        game_frame = tk.LabelFrame(top_frame, text="游戏控制", bg="#16213e", fg="#e0e0e0",
                                    font=("Microsoft YaHei", 9, "bold"), padx=6, pady=4)
        game_frame.pack(side=tk.LEFT, fill=tk.X, expand=True)

        btn_frame = tk.Frame(game_frame, bg="#16213e")
        btn_frame.pack()

        self.btn_launch = ttk.Button(btn_frame, text="启动游戏", style="Game.TButton",
                                      command=self._on_launch)
        self.btn_launch.pack(side=tk.LEFT, padx=3)

        self.btn_multi = ttk.Button(btn_frame, text="多开", style="Game.TButton",
                                     command=self._on_multi)
        self.btn_multi.pack(side=tk.LEFT, padx=3)

        self.btn_stop_game = ttk.Button(btn_frame, text="关闭游戏", style="Game.TButton",
                                         command=self._on_stop_game)
        self.btn_stop_game.pack(side=tk.LEFT, padx=3)

        self.btn_screenshot = ttk.Button(btn_frame, text="截图", style="Game.TButton",
                                          command=self._on_screenshot)
        self.btn_screenshot.pack(side=tk.LEFT, padx=3)

        self.btn_coords = ttk.Button(btn_frame, text="取坐标", style="Game.TButton",
                                      command=self._on_get_coords)
        self.btn_coords.pack(side=tk.LEFT, padx=3)

        action_frame = tk.LabelFrame(top_frame, text="自动功能", bg="#16213e", fg="#e0e0e0",
                                      font=("Microsoft YaHei", 9, "bold"), padx=6, pady=4)
        action_frame.pack(side=tk.LEFT, fill=tk.X, expand=True, padx=(6, 0))

        act_row = tk.Frame(action_frame, bg="#16213e")
        act_row.pack()

        self.btn_daily = ttk.Button(act_row, text="自动日常", style="Action.TButton",
                                     command=lambda: self._run_script("auto_daily.yaml"))
        self.btn_daily.pack(side=tk.LEFT, padx=3)

        self.btn_beast = ttk.Button(act_row, text="天命兽", style="Action.TButton",
                                     command=lambda: self._run_script("auto_destiny_beast.yaml"))
        self.btn_beast.pack(side=tk.LEFT, padx=3)

        self.btn_soul = ttk.Button(act_row, text="战魂殿", style="Action.TButton",
                                    command=lambda: self._run_script("auto_war_soul.yaml"))
        self.btn_soul.pack(side=tk.LEFT, padx=3)

        self.btn_voyage = ttk.Button(act_row, text="远航", style="Action.TButton",
                                      command=lambda: self._run_script("auto_voyage.yaml"))
        self.btn_voyage.pack(side=tk.LEFT, padx=3)

        instance_frame = tk.LabelFrame(self.root, text="实例管理", bg="#16213e", fg="#e0e0e0",
                                        font=("Microsoft YaHei", 9, "bold"), padx=6, pady=4)
        instance_frame.pack(fill=tk.X, padx=10, pady=3)

        inst_row = tk.Frame(instance_frame, bg="#16213e")
        inst_row.pack(fill=tk.X)

        self.instance_listbox = tk.Listbox(inst_row, bg="#0a0a1a", fg="#00ff88",
                                            font=("Consolas", 9), height=3, selectmode=tk.SINGLE)
        self.instance_listbox.pack(side=tk.LEFT, fill=tk.X, expand=True)
        self.instance_listbox.bind("<<ListboxSelect>>", self._on_select_instance)

        inst_btn_frame = tk.Frame(inst_row, bg="#16213e")
        inst_btn_frame.pack(side=tk.RIGHT, padx=(6, 0))

        ttk.Button(inst_btn_frame, text="切换", style="Small.TButton",
                   command=self._on_switch_instance).pack(pady=2)
        ttk.Button(inst_btn_frame, text="关闭", style="Small.TButton",
                   command=self._on_close_instance).pack(pady=2)

        mid_frame = tk.Frame(self.root, bg="#1a1a2e")
        mid_frame.pack(fill=tk.BOTH, expand=True, padx=10, pady=3)

        log_frame = tk.LabelFrame(mid_frame, text="运行日志", bg="#16213e", fg="#e0e0e0",
                                   font=("Microsoft YaHei", 9, "bold"), padx=4, pady=4)
        log_frame.pack(fill=tk.BOTH, expand=True)

        self.log_text = scrolledtext.ScrolledText(log_frame, bg="#0a0a1a", fg="#00ff88",
                                                   font=("Consolas", 9), state="disabled",
                                                   insertbackground="#00ff88", wrap=tk.WORD)
        self.log_text.pack(fill=tk.BOTH, expand=True)

        self.log_handler = LogHandler(self.log_text)

        bottom_frame = tk.Frame(self.root, bg="#0f3460", height=30)
        bottom_frame.pack(fill=tk.X, side=tk.BOTTOM)
        bottom_frame.pack_propagate(False)

        self.status_label = ttk.Label(bottom_frame, text="就绪", style="Status.TLabel")
        self.status_label.pack(side=tk.LEFT, padx=10)

        self.btn_stop = ttk.Button(bottom_frame, text="停止", style="Stop.TButton",
                                    command=self._on_stop)
        self.btn_stop.pack(side=tk.RIGHT, padx=10, pady=3)

        self._set_status("就绪 - 请先启动游戏")
        self._log("自动挂机工具已启动")
        self._log("支持多开: 点击 [多开] 启动第二个游戏窗口")

    def _log(self, msg):
        self.log_handler.write(msg)

    def _set_status(self, msg):
        self.status_label.configure(text=msg)

    def _set_buttons(self, enabled: bool):
        state = "normal" if enabled else "disabled"
        for btn in [self.btn_daily, self.btn_beast, self.btn_soul, self.btn_voyage]:
            btn.configure(state=state)

    def _update_instance_list(self):
        self.instance_listbox.delete(0, tk.END)
        for iid, inst in self.instances.items():
            status = "运行中" if inst.process and inst.process.poll() is None else "已停止"
            window = "有窗口" if inst.controller._window else "无窗口"
            self.instance_listbox.insert(tk.END, f"[{iid}] Port:{inst.port} {status} {window}")
        if self.current_instance:
            self.root.title(f"神将世界 - 自动挂机 (实例 {self.current_instance.instance_id})")

    def _on_select_instance(self, event):
        sel = self.instance_listbox.curselection()
        if not sel:
            return
        idx = sel[0]
        iid = list(self.instances.keys())[idx]
        self.current_instance = self.instances[iid]
        self._update_instance_list()

    def _on_switch_instance(self):
        sel = self.instance_listbox.curselection()
        if not sel:
            messagebox.showinfo("提示", "请先选择一个实例")
            return
        idx = sel[0]
        iid = list(self.instances.keys())[idx]
        self.current_instance = self.instances[iid]
        self._log(f"已切换到实例 {iid} (Port:{self.current_instance.port})")
        self._update_instance_list()

    def _on_close_instance(self):
        sel = self.instance_listbox.curselection()
        if not sel:
            messagebox.showinfo("提示", "请先选择一个实例")
            return
        idx = sel[0]
        iid = list(self.instances.keys())[idx]
        inst = self.instances[iid]
        self._log(f"关闭实例 {iid}...")
        inst.close()
        del self.instances[iid]
        if self.current_instance and self.current_instance.instance_id == iid:
            self.current_instance = None
        self._update_instance_list()
        self._log(f"实例 {iid} 已关闭")

    def _get_or_create_instance(self) -> GameInstance:
        if self.current_instance:
            return self.current_instance
        return self._create_instance()

    def _create_instance(self) -> GameInstance:
        self.instance_counter += 1
        inst = GameInstance(self.instance_counter, self.config)
        self.instances[inst.instance_id] = inst
        self.current_instance = inst
        self._update_instance_list()
        return inst

    def _on_launch(self):
        self._log("正在启动游戏...")
        self._set_status("启动中...")
        threading.Thread(target=self._launch_game, daemon=True).start()

    def _launch_game(self):
        try:
            inst = self._get_or_create_instance()
            ok = inst.launch()
            if ok:
                self._log(f"游戏已启动 (实例 {inst.instance_id}, Port:{inst.port})")
                self._set_status(f"实例 {inst.instance_id} 运行中")
                self._set_buttons(True)
            else:
                self._log("游戏启动但未检测到窗口，可能加载较慢")
                self._set_status("窗口检测中...")
                time.sleep(5)
                inst.controller._find_window()
                if inst.controller._window:
                    self._log("窗口已检测到")
                    self._set_status(f"实例 {inst.instance_id} 运行中")
                    self._set_buttons(True)
                else:
                    self._log("未检测到游戏窗口")
                    self._set_status("启动异常")
            self.root.after(0, self._update_instance_list)
        except Exception as e:
            self._log(f"启动失败: {e}")
            self._set_status("启动失败")

    def _on_multi(self):
        self._log("启动新实例 (多开)...")
        threading.Thread(target=self._launch_multi, daemon=True).start()

    def _launch_multi(self):
        try:
            inst = self._create_instance()
            ok = inst.launch()
            if ok:
                self._log(f"新实例已启动 (实例 {inst.instance_id}, Port:{inst.port})")
                self._set_buttons(True)
            else:
                self._log("新实例启动但未检测到窗口")
            self.root.after(0, self._update_instance_list)
        except Exception as e:
            self._log(f"多开失败: {e}")

    def _on_stop_game(self):
        if self.current_instance:
            self._log(f"关闭实例 {self.current_instance.instance_id}...")
            self.current_instance.close()
            self.current_instance = None
            self._log("游戏已关闭")
            self._set_status("已关闭")
            self._set_buttons(False)
            self._update_instance_list()
        else:
            self._log("没有选中的实例")

    def _on_screenshot(self):
        inst = self.current_instance
        if not inst:
            self._log("没有选中的实例")
            return
        try:
            ts = datetime.now().strftime("%Y%m%d_%H%M%S")
            path = os.path.join(os.path.dirname(__file__), "screenshots",
                                f"instance{inst.instance_id}_{ts}.png")
            inst.controller.screenshot(save_path=path)
            self._log(f"截图已保存: {path}")
        except Exception as e:
            self._log(f"截图失败: {e}")

    def _on_get_coords(self):
        inst = self.current_instance
        if not inst:
            self._log("没有选中的实例")
            return
        try:
            pos = inst.controller.get_mouse_position()
            self._log(f"坐标 (实例 {inst.instance_id}): x={pos[0]}, y={pos[1]}")
        except Exception as e:
            self._log(f"获取坐标失败: {e}")

    def _on_stop(self):
        if self.current_instance and self.current_instance.running:
            self.current_instance.running = False
            self._log("正在停止当前任务...")
            self._set_status("停止中...")

    def _run_script(self, filename: str):
        inst = self.current_instance
        if not inst:
            messagebox.showinfo("提示", "请先启动并选择一个游戏实例")
            return
        if inst.running:
            messagebox.showwarning("提示", "有任务正在运行中，请先停止")
            return
        filepath = os.path.join(self.SCRIPTS_DIR, filename)
        if not os.path.exists(filepath):
            messagebox.showerror("错误", f"脚本不存在: {filename}\n请先配置脚本")
            return
        inst.running = True
        self._set_buttons(False)
        self._log(f"===== [实例 {inst.instance_id}] 开始: {filename} =====")
        self._set_status(f"实例 {inst.instance_id} 执行中: {filename}")
        threading.Thread(target=self._execute, args=(inst, filepath), daemon=True).start()

    def _execute(self, inst: GameInstance, filepath: str):
        try:
            with open(filepath, "r", encoding="utf-8") as f:
                script = yaml.safe_load(f)
            inst.executor.running_flag = lambda: inst.running
            result = inst.executor.execute_script(script)
            if result["passed"]:
                self._log(f"===== [实例 {inst.instance_id}] 完成: {result['name']} =====")
                self._set_status(f"实例 {inst.instance_id} 任务完成")
            else:
                self._log(f"===== [实例 {inst.instance_id}] 失败: {result['name']} =====")
                self._set_status(f"实例 {inst.instance_id} 任务失败")
        except Exception as e:
            self._log(f"执行出错: {e}")
            self._set_status("执行出错")
        finally:
            inst.running = False
            self.root.after(0, lambda: self._set_buttons(True))

    def _on_close(self):
        self._log("正在关闭所有实例...")
        for iid, inst in list(self.instances.items()):
            inst.close()
        self.root.destroy()

    def run(self):
        self.root.mainloop()


if __name__ == "__main__":
    app = AutoGameApp()
    app.run()
