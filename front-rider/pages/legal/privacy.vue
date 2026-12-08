<template>
  <scroll-view class="page" scroll-y>
    <text class="title">快兔配送隐私保护政策</text>
    <text class="updated">更新日期：2026年11月9日</text>
    <view class="section"><text class="heading">一、我们处理的信息</text><text class="body">手机号和微信小程序身份用于骑手登录、账号绑定与安全核验；配送任务中的收货人姓名、电话、地址及定位坐标用于联系收货人、路线导航和订单履约；接单、取货、送达时间及操作日志用于进度展示、结算核对、安全审计和纠纷处理。</text></view>
    <view class="section"><text class="heading">二、权限使用</text><text class="body">手机号快捷验证仅在你主动点击授权按钮后调用。你接单后至确认送达前，平台会在取得授权后获取并上报配送位置，用于向收货人展示配送进度、距离和预计送达时间；无配送中订单或确认送达后立即停止位置更新。地图导航仅在你点击“导航”时使用订单中的收货坐标。</text></view>
    <view class="section"><text class="heading">三、信息使用范围</text><text class="body">订单中的姓名、电话和地址仅用于本次配送及必要的售后处理，不得复制、传播或用于配送以外的目的。平台不会向无关第三方出售个人信息。</text></view>
    <view class="section"><text class="heading">四、保存与保护</text><text class="body">平台采用访问控制、传输加密、操作限流和日志审计等措施保护信息，并在法律法规及订单履约所需期限内保存相关记录。</text></view>
    <view class="section"><text class="heading">五、你的权利</text><text class="body">你可以联系平台运营人员查询、更正骑手账号信息，申请解除微信绑定或注销不再使用的骑手账号。解除绑定前需要完成身份核验。</text></view>
  </scroll-view>
</template>

<style scoped>
.page{height:100vh;padding:34rpx 32rpx calc(40rpx + env(safe-area-inset-bottom));background:#fff;box-sizing:border-box;color:#282d2f}.title{display:block;font-size:38rpx;font-weight:700}.updated{display:block;margin-top:10rpx;color:#8a9194;font-size:21rpx}.section{margin-top:34rpx}.heading{display:block;margin-bottom:12rpx;font-size:27rpx;font-weight:650}.body{display:block;color:#565e61;font-size:24rpx;line-height:1.8}
</style>
