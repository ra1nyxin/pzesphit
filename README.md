# pzesphit

《僵尸毁灭工程》Build 42 本地通知小模组 qwq。角色持续掉血或恐慌时，通知本机 ESP32 通信桥发送 `HIT 1`；状态结束后停止。

先启动现有 `esp32-bridge.ps1`，再运行本项目里的 `pzmod-control-local-bridge.ps1`，最后启用模组进入游戏。退出辅助脚本使用 Ctrl+C。

发送间隔至少 0.1 秒，现有串口桥逐条等待设备回复，因此实际发送速度可能更慢。通知不会积压，桥忙时短暂的掉血可能不会单独触发；同一游戏更新内的多次生命值下降也可能合并。

每次发送时角色头上会显示红色 HIT，联机时其他玩家也能看到。没有 ESP32 的玩家不需要运行辅助脚本。

Local health-loss and panic notifications for Project Zomboid Build 42. Start the existing ESP32 bridge, then run `pzmod-control-local-bridge.ps1` and enable the mod. A red HIT appears above the player after each send, visible to other players in multiplayer. Players without an ESP32 don't need the helper script. Notifications are not queued; short events may be missed while the bridge is busy.
