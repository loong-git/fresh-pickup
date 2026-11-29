package com.fresh.controller;

import com.fresh.annotation.RateLimit;
import com.fresh.common.R;
import com.fresh.dto.ReviewCreateDTO;
import com.fresh.entity.Review;
import com.fresh.interceptor.AuthInterceptor;
import com.fresh.service.ReviewService;
import jakarta.validation.Valid;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.validation.BindingResult;
import org.springframework.validation.FieldError;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

/**
 * 评价接口（T-M1-04 加固 + T-M1-10 去除 @CrossOrigin，全局 CORS 由 config/CorsConfig 统一管理）。
 * T-M2-02/06：提交评价需登录（AuthInterceptor 校验），限流 1 次/10s/用户。
 * M6：userId 由 AuthInterceptor 注入（@RequestAttribute 读取，同 OrderController 口径），
 * 购买归属校验与 reviewer 服务端生成（脱敏手机号）收口在 service 层，前端直传昵称废弃不读。
 * M7：新增 GET /api/reviews/mine（我的评价，需登录）——原类级 /api/dishes/{dishId}/reviews 前缀
 * 下沉为各方法全路径，既有评价列表/提交两接口 URL 与行为均不变；匿名列表规则见 AuthInterceptor。
 */
@RestController
public class ReviewController {

    @Autowired
    private ReviewService reviewService;

    /** 评价列表（签名保持现状）
     *  F-42b 收信封：手工 Map → R.ok(list)；原顶层 total（=list.size()，零信息量）一并去掉，
     *  data 仍是数组本体（C 端两处调用方均按 reviewRes.data 直接取数组）。
     *  P11-2 P3-J：匿名公开读补 IP 档 30/60s（照 StoreController:27 姿势；detail 页一次进页拉
     *  菜品+评价两条，档位远宽于该节奏，不误伤）。
     *  S4/轮19：出参逐键白名单重建（返回形状 List&lt;Review&gt; → List&lt;Map&gt;，URL/限流/过滤语义零变）——
     *  实体直出会带评论者内部 userId（Review.java 无 @JsonIgnore；且不用 @JsonIgnore：它会把商家端
     *  listByMerchant 行里在用的 userId 键一起砍掉），改照 PartnerOrderServiceImpl/MerchantOrderServiceImpl
     *  的逐键白名单重拼口径。键集=C 端该端点两消费方实际消费键的并集（实读定案，一个不少一个不多）：
     *  <ul>
     *    <li>front/pages/detail/detail.vue 评价预览区：id(:184/:key) reviewer(:186-187) rating(:191)
     *        content(:193) images(reviewImages :742) replyContent/replyer/replyTime(:204-209 回复气泡)；</li>
     *    <li>front/pages/review/review.vue 评价列表页（同一 getReviews 端点）：id(:28/:key) reviewer(:194)
     *        rating(:36) content(:40-41) images(:214) createTime(:50 formatTime)。</li>
     *  </ul>
     *  不出的键：userId（本批病根，内部标识）、dishId（路径变量即知）、clientRequestId（F-124 幂等
     *  内部键）、auditStatus（审核内部状态；pending 行已在 SQL 过滤，其余值透出无意义）。
     *  商家端评价管理/审核出参（ReviewServiceImpl#listByMerchant 等）零触碰。 */
    @RateLimit(keyType = RateLimit.KeyType.IP, limit = 30, windowSeconds = 60)
    @GetMapping("/api/dishes/{dishId}/reviews")
    public R<List<Map<String, Object>>> getReviews(@PathVariable Long dishId) {
        return R.ok(reviewService.getReviewsByDishId(dishId).stream()
                .map(this::toPublicReview)
                .collect(Collectors.toList()));
    }

    /**
     * C 端评价行白名单重拼（S4）：键清单即上方 getReviews javadoc 点名的 9 键
     * （消费方并集），LinkedHashMap 键序=渲染阅读序（身份→内容→图→时间→回复），实体/Mapper 行
     * 一律不外泄（同 MerchantOrderServiceImpl「未列的列天然不出」纪律）。
     * images 是 ReviewServiceImpl 批量填充的展示字段（无图恒空数组不出 null）。
     */
    private Map<String, Object> toPublicReview(Review r) {
        Map<String, Object> row = new LinkedHashMap<>();
        row.put("id", r.getId());
        row.put("reviewer", r.getReviewer());
        row.put("rating", r.getRating());
        row.put("content", r.getContent());
        row.put("images", r.getImages());
        row.put("createTime", r.getCreateTime());
        row.put("replyer", r.getReplyer());
        row.put("replyContent", r.getReplyContent());
        row.put("replyTime", r.getReplyTime());
        return row;
    }

    /** 提交评价：@Valid 校验入参（dishId 由路径变量必填），失败返回 400 人话 message；
     *  限流 T-M2-06：1 次/10s/用户；M6 归属校验见 ReviewService#addReview
     *  F-51 收信封（T-M1-02 最后一个已知漏口）：本方法是 f42b 那批刻意留下的写接口——当时「收它需要 POST
     *  真评价写库取证」，取证已由 F-51 的离线信封契约单测补齐（见 controller/ReadEnvelopeContractTest 同形态）。
     *  两出口由手工 Map 换成 R.fail/R.ok，code 与 message 的取值一字未改；400 支因此从「缺 data 键」
     *  变成「显式 data:null」，C 端 request 层只读 body.code/body.message，不受影响。 */
    @RateLimit(limit = 1, windowSeconds = 10)
    @PostMapping("/api/dishes/{dishId}/reviews")
    public R<Review> addReview(@PathVariable Long dishId,
                               @Valid @RequestBody ReviewCreateDTO dto,
                               BindingResult bindingResult,
                               @RequestAttribute(AuthInterceptor.ATTR_USER_ID) Long userId) {
        if (bindingResult.hasErrors()) {
            String message = bindingResult.getFieldErrors().stream()
                    .map(FieldError::getDefaultMessage)
                    .collect(Collectors.joining("；"));
            return R.fail(R.CODE_BAD_REQUEST, message);
        }
        Review review = new Review();
        review.setDishId(dishId);
        review.setRating(dto.getRating());
        review.setContent(dto.getContent());
        // F-124 幂等键透传（可空不强制，旧前端不带照常提交）：service 层按键快查，
        // 命中即返回首次评价行（不落重复行），此处统一回首次行——message 维持原句，前端无感知
        review.setClientRequestId(dto.getClientRequestId());
        // M6：reviewer/userId 均由服务端落（登录手机号脱敏/token 用户），不再取 dto.getReviewer()
        Review saved = reviewService.addReview(review, userId);
        return R.ok(saved, "评价成功");
    }

    /** 我的评价（M7）：/api/reviews/mine 需登录（AuthInterceptor 权限矩阵），userId 同 @RequestAttribute 口径。
     *  P11-2 P3-J：登录读补 USER 档 30/60s（keyType 缺省 USER 维度，同 OrderController.getOrders 家族）。 */
    @RateLimit(limit = 30, windowSeconds = 60)  // 登录读档 30/60s（P3-J，USER 维度）
    @GetMapping("/api/reviews/mine")
    public R<List<Map<String, Object>>> myReviews(@RequestAttribute(AuthInterceptor.ATTR_USER_ID) Long userId) {
        return R.ok(reviewService.listByUser(userId));
    }

    /**
     * 评价图上传（P10-6b D3/m34）：multipart file，需登录（AuthInterceptor 权限矩阵已加
     * ^/api/dishes/\d+/reviews/\d+/images$ 白名单一行）+ review 归属本人 + dish 匹配 +
     * 图数 &lt;3，校验链/落盘/落行收口在 ReviewServiceImpl#addImage（service 层，同 addReview 口径）；
     * 限流照商家上传先例（MerchantController#upload 10 次/分 USER 维度）。
     * 出参契约 D7：R{code:200, data:{path:"/uploads/reviews/…"}}；错误沿用 R 信封
     * （400 校验 / 401 / 403 归属 / 404 评价不存在）。既有评价提交/列表两接口一字未动。
     */
    @RateLimit(limit = 10, windowSeconds = 60)
    @PostMapping("/api/dishes/{dishId}/reviews/{reviewId}/images")
    public R<Map<String, String>> addImage(@PathVariable Long dishId,
                                           @PathVariable Long reviewId,
                                           @RequestParam("file") MultipartFile file,
                                           @RequestAttribute(AuthInterceptor.ATTR_USER_ID) Long userId) {
        String path = reviewService.addImage(userId, dishId, reviewId, file);
        return R.ok(Map.of("path", path), "上传成功");
    }
}
