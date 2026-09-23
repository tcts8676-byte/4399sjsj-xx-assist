import os
import sys
import subprocess
import time

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT_DIR = os.path.dirname(BASE_DIR)


def launch_game():
    ps1 = os.path.join(ROOT_DIR, "launcher.ps1")
    if not os.path.exists(ps1):
        print(f"找不到: {ps1}")
        return
    p = subprocess.Popen(
        ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", ps1],
        cwd=ROOT_DIR,
        creationflags=subprocess.CREATE_NO_WINDOW if sys.platform == "win32" else 0
    )
    print(f"游戏启动中 (pid={p.pid})...")
    return p


def start_monitor():
    print("启动侧边栏监控...")
    print("游戏窗口出现后会自动在其右侧生成控制面板")
    print("按 Ctrl+C 退出")
    import sidebar
    try:
        sidebar.root.mainloop()
    except KeyboardInterrupt:
        print("\n已退出")


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--game":
        launch_game()
        time.sleep(2)
        start_monitor()
    elif len(sys.argv) > 1 and sys.argv[1] == "--monitor":
        start_monitor()
    else:
        print("=" * 40)
        print("  神将世界 自动挂机工具")
        print("=" * 40)
        print()
        print("  1. 启动游戏 + 监控")
        print("  2. 仅监控 (已手动打开游戏)")
        print("  3. 仅启动游戏")
        print()
        choice = input("选择 (1/2/3): ").strip()
        if choice == "1":
            launch_game()
            time.sleep(2)
            start_monitor()
        elif choice == "2":
            start_monitor()
        elif choice == "3":
            launch_game()
            input("按回车退出...")
        else:
            print("无效选择")


if __name__ == "__main__":
    main()
