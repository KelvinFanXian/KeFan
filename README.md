<p align="center"><img src="docs/images/kefan-logo.png" width="128" alt="KeFan 双风扇 Logo"></p>
<h1 align="center">KeFan</h1>

KeFan 是一款独立开发的 macOS 菜单栏工具，专门用来自定义风扇转速。你可以分别设置左、右风扇的目标转速，保存为档位，再从菜单栏一键切换。

- 点击菜单栏风扇图标看当前转速。**Default** 把风扇交给 macOS，**Full** 使用各自的最高转速。
- 点击齿轮编辑档位。拖动档位右侧的把手可重排，菜单栏即时同步。已有 KeFan 档位和顺序可直接读取。
- 手动档位在退出 KeFan、连接中断或温度过高时交还 macOS。手动控速首批支持 MacBookPro18,3（M1 Pro），运行要求 macOS 14 或更新版本。

## 构建和安装

```bash
bash Scripts/test.sh
bash Scripts/package-release.sh
```

将 `dist/tiny/KeFan.app` 拖到“应用程序”并打开。读转速和编辑档位无需后台服务。
首次使用控速时，从菜单里的「启用手动控速」复制安装命令，在终端执行并完成管理员授权。
如果以前装过旧版服务，先在旧版选 **Default** 并退出，将安装命令末尾加上 `--replace-legacy`。

也可以直接从终端读取硬件状态：

```bash
/Applications/KeFan.app/Contents/MacOS/KeFan --status
```

风扇读写和控制服务均为自行实现。应用只使用 macOS 系统框架，无第三方代码依赖。

项目采用 [MIT 许可证](LICENSE)。
