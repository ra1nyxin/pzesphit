<img width="100%" height="100%" alt="awa" src="https://github.com/user-attachments/assets/05d595fc-83a8-491d-951e-75be99c1efc9" />

# pzesphit

《僵尸毁灭工程》Build 42 本地通知小模组。角色持续掉血或恐慌时，通知本机 ESP32 通信桥发送 `HIT 1`；状态结束后停止。

先确保 ESP32-S3 已烧录好所需固件、通电并连接电脑，然后在 PowerShell 中依次运行：

```powershell
.\esp32-bridge.ps1
```

保持第一个窗口运行，再打开另一个 PowerShell 窗口，运行：

```powershell
.\pzmod-control-local-bridge.ps1
```

然后启用模组进入游戏就好。桥接脚本默认使用 `COM3` 和 115200 波特率，串口不同的话可以用 `-SerialPort COM4` 之类的参数指定。退出辅助脚本使用 Ctrl+C。

发送间隔至少 0.1 秒，现有串口桥逐条等待设备回复，因此实际发送速度可能更慢。通知不会积压，桥忙时短暂的掉血可能不会单独触发；同一游戏更新内的多次生命值下降也可能合并。

每次发送时角色头上会显示红色 HIT，联机时其他玩家也能看到。没有 ESP32 的玩家不需要运行辅助脚本。

已经实测过啦，效果非常不错捏 qwq！使用中遇到问题欢迎在 [Issues](https://github.com/ra1nyxin/pzesphit/issues) 里告诉我。

Local health-loss and panic notifications for Project Zomboid Build 42. Flash the required firmware onto your ESP32-S3, power it on, and connect it to your computer. Run `esp32-bridge.ps1` first, then run `pzmod-control-local-bridge.ps1` in another PowerShell window and enable the mod. The default serial port is `COM3` at 115200 baud; use `-SerialPort COM4` to select another port.

A red HIT appears above the player after each send, visible to other players in multiplayer. Players without an ESP32 don't need the helper script. Notifications are not queued; short events may be missed while the bridge is busy. It's been tested and feels great qwq! Found a problem? Please open an [issue](https://github.com/ra1nyxin/pzesphit/issues).

## License

MIT
