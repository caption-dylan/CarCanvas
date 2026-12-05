# 昂科威 Plus 原厂壁纸库

2026-12-05 搜索 GitHub 仓库及相关项目，未发现可确认完整且可再分发的 2026 款昂科威 Plus 原厂车机壁纸资源。搜索结果：
- https://github.com/yctaii/carplus ：车机相关应用，仅发现一个默认壁纸文件，不能确认是完整原厂资源。
- https://github.com/dlutwizard/car-viewer-3d ：车辆模型及缩略图（包括 2019 Envision 模型），不是车机原厂壁纸图库。
- https://github.com/LinkPass888/CarCanvas ：CarPlay 壁纸修改工具，只有 UI 壁纸选择截图，不是别克原厂壁纸库。
- https://github.com/Dcsyhi1998/CarCanvas ：原版工具，无车型壁纸图库。

不将未知来源的素材、其他车型的壁纸或程序生成的测试图标为原厂图片。

## iOS 使用

点击目标缓存的图片预览，先打开应用内置壁纸库。可直接选完全透明、Alpha 测试条纹或纯黑背景，默认使用所选缓存的真实尺寸进行裁剪，再走原有暂存、应用及备份流程；也保留从相册选择的选项。透明图不保证系统合成支持透明。

## 添加已获授权的原厂图片

将每张 PNG/JPEG 加入 CarCanvas/Assets.xcassets，imageset 命名以 BuickOEM_ 开头。然后更新 BuickWallpaperCatalog.dataset/catalog.json，数组每条记录包含 id（唯一）、title、asset（imageset 名）、source（可追溯来源）、license（允许分发的授权依据）。应用自动读取内置资源并显示。只有明确允许分发的图片才提交到公开仓库。当前原厂清单为空，不宣称已收录全部壁纸。
