# 快兔配送 iOS 发布准备与 TestFlight 操作单

状态（2026-11-14更新）：原Release归档已成功导出App Store分发签名IPA，包内签名校验通过；仅签名技术验证，诊断配置尚不具备发布/完整TestFlight测试条件。未上传、未提交审核、未发布。

## 当前已验证

- 项目为现有 rider-app，Bundle ID com.kuaintu.kuaintuRider，显示名快兔配送，版本1.0.0、构建1，最低iOS15.0，支持iPhone/iPad。没有创建新App或改Bundle ID。
- Flutter3.50.0 / Dart3.14.0 / Xcode27.2 / iphoneos27.2，现有 Swift Package Manager 依赖构建成功，没有安装新软件或升级依赖。
- 通过 `flutter build ipa --release --no-codesign --no-pub` 生成 build/ios/archive/Runner.xcarchive；实际162459390字节（约162.5MB）。没有IPA，不能安装或上传；未签名归档不等于正式分发签名成功。
- 编译时只用候选测试域名作常量，不进行网络请求；法律配置为空，所以应用保留原门禁。此产物仅检查原生Release编译/打包，不是可用的审核版本。
- 完整证据见 ../build/ios-release-verification.json。原生协议链接处理编译通过；实际Safari打开及iPhone权限流程待真机验证。

本次可复现的检查命令（不访问接口、不签名、不上传）：

```sh
KUAITU_IOS_LOCAL_INSPECTION=1 flutter build ipa --release --no-codesign --no-pub \
  --dart-define=API_BASE_URL=https://rider-test.ssszhuo.com
```

## 本轮本地修改

- ios/Runner/AppDelegate.swift：实现现有 openLegalDocument 平台通道的iOS端，只打开合法HTTPS文档，其他未实现方法明确返回未实现。
- ios/Runner/PrivacyInfo.xcprivacy、Runner.xcodeproj/project.pbxproj：打包所需用途清单并接入Release构建检查。
- ios/Runner/Assets.xcassets/AppIcon.appiconset内19个既有槽位：替换Flutter模板图标，复用assets/images/kuaintu-rider-logo.png骑手素材，正确尺寸、RGB无透明度。此为既有红黄方形骑手品牌，与新登录页橙兔品牌存在差异，最终发布前需本人确认品牌统一；本轮不修改登录页设计或生成新品牌。
- ios/Runner/Assets.xcassets/LaunchImage.imageset内3张图及Base.lproj/LaunchScreen.storyboard：空白1像素模板改为既有品牌静态启动图，固定160pt居中，无动画。
- tool/validate_ios_release.py、tool/test_validate_ios_release.py：离线发布配置检查及10项测试。
- config/ios-*.example.json、appstore/：无凭据配置模板及审核材料草稿。

现有lib/*.dart、pubspec.yaml、pubspec.lock与备份SHA256一致；不改变业务逻辑、登录视觉、Android定位/通知。备份目录记录于build/ios-release-backup-path.txt，逐文件回退，不使用git reset或覆盖整个项目。

## 真正阻塞与签名步骤

1. **账号归属与登录已确认**：本人已确认账号合法归属，并完成Xcode账号切换。2026-11-14复核：Xcode显示与网页一致的付费Developer Team及Admin权限；Manage Certificates列表为空，security find-identity仍为0个可用签名身份，两个标准目录无描述文件，工程无DEVELOPMENT_TEAM。未创建证书、注册App ID或修改账号资料。
2. **首次服务条款**：App Store Connect停在服务条款确认页面。未代签，所以不能查看App列表，不能断言已有或没有“快兔配送”记录。本人处理条款后先按Bundle ID查重，存在则复用。当前没有重复创建记录。
3. **最少签名操作**：确认账号后在Xcode Settings→Accounts登录同一真实账号；打开现有ios/Runner.xcworkspace，在Runner→Signing & Capabilities选确认过的Team。先检查该Team中现有Identifier/证书/描述文件，复用可用配置；没有时由本人授权Xcode自动管理签名或手工创建。不要把P12、私钥、密码、Apple API密钥上传到聊天或Git。
4. **HTTPS**：独立rider-test.ssszhuo.com尚未可用，候选正式host fresh.ssszhuo.com仅存在于现有白名单，不能等同已获准接入生产。先完成独立HTTPS/WSS环境及模拟账号。生产域名、短信支付、隐私数据规则另行确认，本轮未连接或修改服务器。
5. **合规功能**：正式App政策/协议URL、账号注销后端及处理规则仍缺；不能用小程序政策替代。通知和定位描述必须与iOS实测一致。
6. **iOS平台功能**：仅有使用期间定位描述与通用Geolocator流；没有AppleSettings后台配置、UIBackgroundModes=location、Always用途声明、UserNotifications/APNs注册、推送entitlement或云端APNs提供器。暂未添加虚假后台/推送权限。这些是下一项iOS核心功能工作，Android通过不代表iOS通过。杀进程后位置/通知不可承诺。

## TestFlight准备顺序（未执行上传）

1. 确认账号→处理首次条款→核对/复用Bundle ID对应App记录；没有记录时先经本人确认创建，名称可用性仅后台能确认。
2. 完成HTTPS、政策、注销和iPhone权限/后台/通知实际实现；准备不依赖Mac/USB的审核专用骑手和模拟任务。
3. 从config/ios-testflight.example.json复制到私有确认配置，填写经批准的政策URL及版本。模板为空项故意不能通过发布检查。正式App Store模板ALLOW_PRODUCTION_API默认false，须明确批准才可开启；默认App Store通道会拒绝测试host。不得把测试TestFlight构建直接提交正式上架。
4. 在已配置签名的本机执行正式Release归档；例如 `flutter build ipa --release --dart-define-from-file=/本地私有路径/approved-testflight.json`。**此命令只在签名、Team和真实配置具备后执行，本轮未执行**。构建号需结合App Store既有记录递增，不盲目重用1。
5. Xcode Organizer核对Archive的Team、Bundle ID、版本、entitlements、API/政策配置、隐私报告、加密信息。检查证书/描述文件匹配与有效期，仍保持不上传。
6. 只有本人明确批准上传后才Distribute App→App Store Connect上传。处理加密问卷、测试说明和联系人，先内部小范围TestFlight，再外部测试（可能需Beta审核）。构建最长测试90天；官方上限100名内部/10000名外部测试者，不代表需要添加这么多人。
7. iPhone目标验收只覆盖iOS差异：冷启动Token恢复、权限拒绝与恢复、协议打开、退出及注销、锁屏位置1/5/10分钟、APNs通知点击/去重、进程终止通知限制、Wi-Fi/移动网络恢复、接单到送达。仅必要模拟业务，不重复Android已验证的长测。
8. 本人确认账号主体、合规材料及App Store最终构建后，才另行授权提交审核与手动发布；不默认自动发布。

草稿与官方参考：

- zh-Hans.draft.json：名称、副标题、描述、关键词；不得填虚假运营主体/支持链接。
- privacy-worksheet.md：实际数据类型及未确认事项，不自动提交隐私标签。
- review-notes-template.md：截图规格、审核账号和操作说明。
- https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/

**当前下一步：由本人在Xcode的Manage Certificates窗口创建Apple Distribution证书，或明确授权后由助手操作。** 这将生成本机私钥并向Apple申请分发证书；不导出或上传私钥，不撤销其他证书，不等于上传构建。证书完成后再配置工程Team及App ID/描述文件，并核实App Store Connect记录。HTTPS及合规配置仍需完成，不能仅凭证书就上传当前诊断归档。

## 分发签名执行结果（2026-11-14）

- 本人创建的Apple Distribution证书与本机私钥已配对。初次实际codesign因缺WWDR G3中间证书失败；从现有Xcode官方安装包复用AppleWWDRCA-2030.cer，经系统验证后仅添加到用户login钥匙串，未自定义信任、未移除旧证书、未导出私钥。之后security find-identity为1个有效身份，临时程序签名及验证均成功。
- Runner Release已配置确认过的Team、Automatic签名及Apple Distribution；Bundle ID保持com.kuaintu.kuaintuRider。工程变更前备份路径在build/ios-distribution-backup-path.txt。
- 原build/ios/archive/Runner.xcarchive保留不动，复制至build/ios-signing/SigningValidation.xcarchive后执行一次exportArchive，无重新编译；destination=export、method=app-store-connect、testFlightInternalTestingOnly=true、uploadSymbols=false。Xcode返回EXPORT SUCCEEDED，未执行upload。
- 已匹配并下载iOS Team Store Provisioning Profile: com.kuaintu.kuaintuRider。application-identifier匹配、get-task-allow=false、不含设备UDID，有效期至2027-11-14。
- IPA：build/ios-signing/export/kuaintu_rider.ipa；codesign --verify --deep --strict通过，证书链为Apple Distribution→Apple WWDR→Apple Root CA。详细结果见build/ios-signing/signed-export-verification.json。没有导出或传输证书私钥。
- 此IPA在签名/封装层面成功，但来自先前诊断归档，HTTPS测试服务、正式政策/协议URL及法律版本仍未配置齐全；不可把技术导出成功等同可用审核包或已通过Apple上传校验。下一步先确认可用独立HTTPS接口与正式App法律文档，再按真实配置构建签名归档；上传须另获明确批准。
