# 来源

KeFan 最初基于 [MacFanPro](https://github.com/macfanpro/macfanpro) v0.2.3.68（提交 `32284c6f5fdab11c85066631055b06806710f265`）。MacFanPro 源于 [ThermalForge](https://github.com/ProducerGuy/ThermalForge) v0.2.3（提交 `3fbaa527aee05a5a0ed2606f00b50254df9d614f`）。本仓库从 KeFan 独立版起记录提交，旧版的本机验证见 [历史验证记录](docs/kefan-validation-20261210.md)。

当前版本使用重新编写的 SMC 读写和 XPC 控制服务，保留 KeFan 的档位界面与数据格式。AppleSMC 封包和键值参考 [AppleSMC reference](https://github.com/omar16100/fanpro/blob/main/docs/smc_reference.md) 及本机读取验证。

原始版权和 MIT 许可保留在 [LICENSE](LICENSE)。旧版本的 Swift Argument Parser 许可保留在 [ThirdPartyNotices](ThirdPartyNotices)，当前版本已移除该依赖。
