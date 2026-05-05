# Password Manager

一个移动优先的离线密码管理器。

## 当前能力
- 主密码初始化与解锁
- 本地单文件加密存储
- 密码条目新增、编辑、删除、搜索、复制
- 手动锁定、后台超时自动锁定与重置本地数据
- Git 远端 URL 配置
- 应用内 SSH 公钥生成与展示
- 手动同步状态展示

## 文档
- [产品与范围](docs/需求文档.md)
- [当前实现与架构](docs/当前实现整理.md)
- [开发与测试](docs/开发与测试.md)

## 开发
```bash
flutter test
flutter analyze
```

## 说明
- 新版本不兼容旧 `vault.enc`。
- 同步只支持远端仓库 URL，不支持本地仓库路径模式。
- 默认测试集不依赖外部仓库或环境变量。
- 会话锁定采用“记录进入后台时间，恢复前台时再判断是否超时”的策略，不依赖后台定时器或后台服务。

## Linux 构建临时修复
- 当前 `git2dart_binaries 1.10.3` 的 Linux 插件包存在文件名不一致问题：CMake 期望 `libgit2-1.6.2.so`，但包内实际只有 `libgit2.so`。
- 如果 `flutter build linux` 失败并出现 `file INSTALL cannot find ... libgit2-1.6.2.so`，先执行下面的临时修复：

```bash
cd ~/.pub-cache/hosted/pub.flutter-io.cn/git2dart_binaries-1.10.3/linux
ln -s libgit2.so libgit2-1.6.2.so

cd password_manager
flutter clean
flutter pub get
flutter build linux
```

- 这是本机级临时修复。更换机器、清理 pub cache 或 CI 环境后需要重新处理。
