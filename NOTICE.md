# 版权与历史说明

KeFan 独立版专门用于保存和切换左右风扇的自定义转速档位。SMC 读写和 XPC 控制服务为独立实现，档位数据格式兼容旧版。AppleSMC 封包和键值以本机读数验证，并参考 [AppleSMC 接口资料](https://github.com/omar16100/fanpro/blob/main/docs/smc_reference.md)。

早期版本基于 [MacFanPro](https://github.com/macfanpro/macfanpro) v0.2.3.68（提交 `32284c6f5fdab11c85066631055b06806710f265`）。MacFanPro 源于 [ThermalForge](https://github.com/ProducerGuy/ThermalForge) v0.2.3（提交 `3fbaa527aee05a5a0ed2606f00b50254df9d614f`）。本仓库从 KeFan 独立版起记录提交。旧版的本机验证见 [历史验证记录](docs/kefan-validation-20261210.md)。

原始版权和 MIT 许可保留在 [LICENSE](LICENSE)。旧版本的 Swift Argument Parser 许可保留在 [ThirdPartyNotices](ThirdPartyNotices)，当前版本已移除该依赖。
