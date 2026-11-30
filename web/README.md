# Reloc Web Demo

这是 Reloc 的独立浏览器端演示页面，位于 `web/`，不修改原生 iOS 源码、Xcode 工程或 MFi 资源。

## 运行

直接使用静态文件托管打开 `index.html` 即可。页面使用 Leaflet 与 OpenStreetMap 瓦片，需要网络连接。

## 当前能力

- 地图点击添加路线点、拖动标记微调
- WGS-84 经纬度输入
- 浏览器定位（仅获取当前设备真实位置）
- 网页地图内路线动画预览
- GPX 导入与导出
- 手机与桌面响应式布局

## 明确限制

浏览器沙盒不能调用 Reloc 原生 iOS 的 CoreAccessories / iAP2 / MFi-v3 通道，也不能向 iOS CoreLocation 注入外设 GPS 数据。本 Demo 的路线动画仅用于网页预览，不会改变系统定位。

原生 iOS 工程与原有 IPA 构建工作流保持独立。
