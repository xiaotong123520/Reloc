# Fork 借鉴记录（AGPL-3.0）

上游 Reukix/Reloc 已停更。本 fork（xiaotong123520/Reloc）参考了其他开源 fork 的功能与优化思路，代码为本仓库自写实现，遵循 AGPL-3.0。以下逐项注明来源与合入状态。

## hankinsus/MFi-v3

已合入：

- 地图链接粘贴选点（`MapLinkParser`）
- 阶梯式刷新倒计时（`RefreshCountdownPreset.effectiveSeconds`）
- QX 等防回弹规则（`ProxyRuleFormat`，含 Quantumult X 格式）
- MFi 凭据运行时导入：设置页两步选文件（certificate.p7b → identity.pk8），校验文件大小与签名器可构造后存入钥匙串（`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`），导入凭据优先于内置、可移除（`MFiCredentialKeychain`）
- LongJump 冷启动预热：>15 km 跳转时卫星数 6→11、HDOP 2.2→0.7 渐进接入 NMEA 生成（`NMEATelemetrySynthesizer.beginLongJumpWarmup`，会话启动与中途跳点均触发）
- WiFi 模式设置（自动/保持开启/关闭）+ 刷新指引文案（设置页与画中画浮窗；非越狱应用无法直接开关 Wi-Fi，仅作指引）
- 预置收藏城市：东京、纽约、洛杉矶、伦敦、新加坡、香港、首尔，30 km 内已有收藏则不重复添加，仅播种一次
- 协议日志开关：关闭后不再写入新的协议事件
- SideStore/AltStore 源：仓库根目录 `source.json`（发布 Release 时需上传名为 `Reloc-unsigned.ipa` 的资产并同步版本号/大小）
- `scripts/check-no-credentials.sh`：CI 凭据守卫（检查凭据文件、MFi 目录非空文件、PEM 私钥块）
- 默认值：NMEA 间隔默认 2 s、微漂移默认开启（已有用户设置不受影响）

未采纳：移除轨迹/摇杆（本 fork 保留轨迹模拟与虚拟摇杆）。

## copymuse/iReloc

已合入：

- 应用内手动检查更新：设置「关于」区按钮调用 GitHub Releases API（xiaotong123520/Reloc），比较版本号并可打开 Release 页面；无 Release 时明确提示
- 全球搜索增加 Photon 源：与 Nominatim 并发查询、合并去重（`GlobalPlaceSearch`）
- PiP 设置路径提示：设置「关于」区注明「设置 > 通用 > 画中画 > 自动开启画中画」（此前无此提示，本次新增）

未采纳：品牌绑定凭据保险库/防篡改（与开源自签分发相冲突，且凭据改为用户运行时导入钥匙串）。

## NepetaDev/Relocate（CatLoc）

已合入：

- 收藏重排：列表 `onMove` 拖动排序并持久化（筛选状态下重排可见子集，其余收藏相对位置不变）
- 关于页使用说明入口：设置「关于」区打开内置使用说明

未采纳：

- DVT 双模式（开发者定位模拟引擎 + 隧道扩展）：需要整套开发者模拟引擎、设备配对与 Packet Tunnel 扩展，与本 fork 的本机虚拟外设路线不同，未合入
- 按 App 覆盖位置、NoGPS、ControlCenter 模块等：属越狱能力，非越狱设备做不到，未合入
- 删除轨迹/摇杆、删除语言：本 fork 保留（轨迹、摇杆、6 语）

## 本 fork 已有（非借鉴）

轨迹/摇杆 GPX 导入导出、6 语本地化、路线统计与海拔剖面、KML/GeoJSON 导出、多格式坐标复制等。
