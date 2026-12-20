# Fork 借鉴记录（AGPL-3.0）

上游 Reukix/Reloc 已停更。本 fork 参考了其他开源 fork 的优化思路，代码为本仓库自写实现，遵循 AGPL-3.0：

- hankinsus/MFi-v3：地图链接粘贴选点、阶梯式刷新倒计时、CI 凭据守卫思路、SideStore 源思路。其移除轨迹/摇杆的做法未采纳（本 fork 保留）。
- copymuse/iReloc：UI 精修与持续发布思路；其品牌绑定凭据保险库/防篡改未采纳。
- NepetaDev/Relocate：收藏重排、保存地图类型等小优化思路（本 fork 已有地图源持久化）。
