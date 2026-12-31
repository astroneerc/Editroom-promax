// This file includes modified data from GuanYixuan's pyJianYingDraft
// (pyJianYingDraft/metadata/transition_meta.py), licensed under Apache-2.0.
// Studio adapts the names and default durations, changes the structure and categories,
// and assigns its own identifiers and renderers. See Resources/NOTICE.txt.
extension TransitionKind {
    static let catalogue = """
dissolve|基础|叠化|0.5|Base
season0|氛围叠化|初雪溶解|0.9|Atmosphere
season1|氛围叠化|樱花交叠|0.9|Atmosphere
season2|氛围叠化|暖光换景|0.9|Atmosphere
season3|氛围叠化|金粉显影|0.9|Atmosphere
season4|氛围叠化|棱镜交错|0.9|Atmosphere
season5|氛围叠化|信号跳切|0.9|Atmosphere
season6|氛围叠化|波纹穿越|0.9|Atmosphere
season7|氛围叠化|颗粒交叠|0.9|Atmosphere
season8|氛围叠化|气泡浮现|0.9|Atmosphere
season9|氛围叠化|彩带揭幕|0.9|Atmosphere
season10|氛围叠化|桃心交叠|0.9|Atmosphere
season11|氛围叠化|星雨切换|0.9|Atmosphere
dipToBlack|基础|过黑|0.5|Base
wipe|基础|左至右擦除|0.5|Base
dipToWhite|基础|过白|0.5|Base
smoothDissolve|基础|柔和叠化|0.5|Base
slideLeft|推移|向左推移|0.5|Base
slideRight|推移|向右推移|0.5|Base
slideUp|推移|向上推移|0.5|Base
slideDown|推移|向下推移|0.5|Base
coverLeft|推移|卡片盖入|0.5|Base
pullRight|推移|卡片抽离|0.5|Base
diagonalSlide|推移|斜向推移|0.5|Base
whipPan|运镜|横向甩镜|0.5|Base
whipTilt|运镜|纵向甩镜|0.5|Base
zoomIn|运镜|快速推进|0.5|Base
zoomOut|运镜|快速拉远|0.5|Base
spin|运镜|顺时针旋转 · 经典|0.5|Base
spinBack|运镜|反向旋转|0.5|Base
barrel|运镜|鱼眼穿梭|0.5|Base
ripple|运镜|水波扩散|0.5|Base
iris|遮罩|圆形扩张|0.5|Base
irisClose|遮罩|圆形收拢|0.5|Base
diamond|遮罩|菱形展开|0.5|Base
split|遮罩|两侧拉幕|0.5|Base
letterbox|遮罩|宽银幕|0.5|Base
diagonal|遮罩|斜切扫过|0.5|Base
clock|遮罩|时针扫过|0.5|Base
flash|光影|闪白 · 经典|0.5|Base
warmLeak|光影|琥珀漏光|0.5|Base
blueLeak|光影|冷光掠过|0.5|Base
bloom|光影|高光泛白|0.5|Base
streak|光影|横向光束|0.5|Base
prism|光影|棱镜折射|0.5|Base
defocus|虚焦|焦点切换|0.5|Base
bokeh|虚焦|光斑虚化|0.5|Base
tiltShift|虚焦|移轴过渡|0.5|Base
streakBlur|虚焦|横向拖影|0.5|Base
radialBlur|虚焦|径向虚焦|0.5|Base
pixelate|MG|像素化|0.5|Base
blinds|MG|百叶窗 · 经典|0.5|Base
mosaic|MG|方块渐显|0.5|Base
checker|MG|棋盘交错|0.5|Base
stair|MG|阶梯推进|0.5|Base
glitch|MG|信号错位|0.5|Base
scan|MG|扫描线|0.5|Base
burn|胶片|胶片灼烧|0.5|Base
filmRoll|胶片|胶片过片|0.5|Base
leader|胶片|老片闪烁|0.5|Base
brightLuma|胶片|亮部先现|0.5|Base
darkLuma|胶片|暗部先现|0.5|Base
studio0|立体|3D空间|1.500|Motion
studio1|幻灯片|上下翻页|1.000|Motion
studio2|推移|上移|0.500|Motion
studio3|推移|下移|0.500|Motion
studio4|运镜|中心旋转|0.500|Motion
studio5|叠化|云朵|0.500|Organic
studio6|运镜|倒影|0.500|Motion
studio7|自然|冰雪结晶|0.500|Organic
studio8|综艺|冲鸭|0.500|Graphic
studio9|分割|分割|0.500|Graphic
studio10|分割|分割 II|0.500|Graphic
studio11|分割|分割 III|0.500|Graphic
studio12|分割|分割 IV|0.500|Graphic
studio13|分割|前后对比 II|0.800|Graphic
studio14|叠化|动漫云朵|0.500|Graphic
studio15|扭曲|动漫漩涡|0.500|Graphic
studio16|自然|动漫火焰|0.500|Graphic
studio17|自然|动漫闪电|0.500|Graphic
studio18|扭曲|压缩|0.500|Motion
studio19|叠化|叠加|1.000|Organic
studio21|推移|右移|1.000|Motion
studio22|推移|向上|1.000|Motion
studio23|遮罩|向上擦除|0.500|Graphic
studio24|推移|向下|1.000|Motion
studio25|遮罩|向下擦除|0.500|Graphic
studio26|推移|向下流动|0.500|Motion
studio27|推移|向右|1.000|Motion
studio28|推移|向右上|0.500|Motion
studio29|推移|向右下|0.500|Motion
studio30|扭曲|向右拉伸|0.500|Motion
studio31|遮罩|向右擦除|0.500|Graphic
studio32|推移|向右流动|0.500|Motion
studio33|推移|向左|0.500|Motion
studio34|推移|向左上|0.500|Motion
studio35|推移|向左下|0.500|Motion
studio36|扭曲|向左拉伸|0.500|Motion
studio37|遮罩|向左擦除|0.500|Graphic
studio38|扭曲|吸入|1.000|Motion
studio39|胶片|回忆下滑|1.000|Motion
studio40|分割|圆形分割 II|0.800|Graphic
studio41|遮罩|圆形扫描|1.000|Graphic
studio42|遮罩|圆形遮罩|0.500|Graphic
studio43|遮罩|圆形遮罩 II|1.000|Graphic
studio44|胶片|复古放映|0.600|Light
studio45|胶片|岁月的痕迹|1.000|Light
studio46|幻灯片|左下角 II|0.700|Motion
studio47|推移|左移|1.000|Motion
studio48|遮罩|开幕|0.500|Graphic
studio49|综艺|弹幕转场|4.000|Graphic
studio50|运镜|弹跳|0.500|Motion
studio51|拍摄|打板转场 I|4.000|Graphic
studio52|拍摄|打板转场 II|4.000|Graphic
studio53|拍摄|抖动|0.800|Motion
studio54|拍摄|抖动 II|0.800|Motion
studio55|运镜|抠像旋转|0.800|Motion
studio56|扭曲|拉伸|1.200|Motion
studio57|扭曲|拉伸 II|0.600|Motion
studio58|运镜|拉远|1.000|Motion
studio59|拍摄|拍摄器|0.500|Light
studio60|运镜|推近|1.000|Motion
studio61|纸与笔|撕纸拉屏|0.700|Organic
studio62|运镜|放射|1.000|Motion
studio63|故障|故障|1.000|Light
studio64|幻灯片|故障拼贴|1.000|Light
studio65|分割|斜向分割|0.500|Graphic
studio66|光影|星星|0.500|Graphic
studio67|光影|星星 II|0.500|Graphic
studio68|模糊|模糊|0.500|Light
studio69|分割|横向分割|0.500|Graphic
studio70|分割|横向拉幕|1.000|Graphic
studio71|模糊|横向模糊|0.500|Light
studio72|遮罩|横线|0.500|Motion
studio73|自然|气泡转场|4.000|Graphic
studio74|叠化|水墨|0.500|Organic
studio75|扭曲|水波卷动|0.500|Motion
studio76|扭曲|水波向右|0.500|Motion
studio77|扭曲|水波向左|0.500|Motion
studio78|光影|泛光|1.000|Light
studio79|叠化|泛白|1.000|Light
studio80|遮罩|波点向右|0.500|Graphic
studio81|叠化|渐变擦除|1.000|Organic
studio82|推移|滑动|1.000|Motion
studio83|扭曲|漩涡|1.000|Motion
studio84|叠化|烟雾转场|1.500|Organic
studio85|综艺|爱心|0.500|Graphic
studio86|综艺|爱心 II|0.500|Graphic
studio87|综艺|爱心上升|0.500|Graphic
studio88|故障|电视故障 I|1.600|Light
studio89|故障|电视故障 II|1.600|Light
studio90|遮罩|画笔擦除|0.500|Organic
studio91|光影|白光快闪|0.400|Light
studio92|纸与笔|白色墨花|0.500|Organic
studio93|叠化|白色烟雾|0.500|Organic
studio94|遮罩|百叶窗|0.500|Graphic
studio95|遮罩|眨眼|0.500|Graphic
studio96|分割|矩形分割|0.500|Graphic
studio97|分割|窗格|0.500|Graphic
studio98|立体|立方体|0.500|Motion
studio99|分割|竖向分割|0.500|Graphic
studio100|分割|竖向拉幕|1.000|Graphic
studio101|模糊|竖向模糊|0.800|Light
studio102|模糊|竖向模糊 II|0.660|Light
studio103|遮罩|竖线|0.500|Graphic
studio104|推移|箭头向右|0.500|Graphic
studio105|自然|粒子|0.500|Graphic
studio106|幻灯片|翻篇|1.300|Motion
studio107|幻灯片|翻页|0.500|Motion
studio108|故障|色差逆时针|1.000|Motion
studio109|故障|色差顺时针|1.000|Motion
studio110|叠化|色彩溶解|0.500|Organic
studio111|叠化|色彩溶解 II|1.000|Organic
studio112|叠化|色彩溶解 III|1.000|Organic
studio113|MG|蓝色线条|0.500|Graphic
studio114|运镜|逆时针旋转|0.500|Motion
studio115|运镜|逆时针旋转 II|0.800|Motion
studio116|立体|镜像翻转|1.000|Motion
studio117|叠化|闪白|0.500|Light
studio118|叠化|闪白 II|0.300|Light
studio119|叠化|闪黑|0.500|Light
studio120|故障|雪花故障|1.000|Light
studio121|模糊|雾化|1.200|Organic
studio122|拍摄|震动|1.000|Motion
studio123|运镜|顺时针旋转|0.500|Motion
studio124|运镜|顺时针旋转 II|0.800|Motion
studio125|故障|频闪|0.500|Light
studio126|遮罩|风车|0.500|Motion
studio127|故障|马赛克|1.000|Graphic
studio128|MG|黑色块|0.500|Graphic
studio129|叠化|黑色烟雾|0.500|Organic
studio130|胶片|2024回忆流|2.000|Light
studio131|光影|X形震闪|1.000|Light
studio132|扭曲|万花筒|0.800|Motion
studio133|分割|三屏放大|1.000|Graphic
studio134|分割|三屏滑入|1.000|Graphic
studio135|分割|三屏闪切|0.800|Graphic
studio136|推移|下滑|0.550|Motion
studio137|分割|中心切开|2.000|Graphic
studio138|特效|二次元烟效|1.920|Organic
studio139|叠化|云朵 II|0.500|Organic
studio140|模糊|亮点模糊|1.000|Light
studio141|幻灯片|便利贴|1.100|Graphic
studio142|故障|信号故障|0.500|Light
studio143|故障|信号故障 II|0.670|Light
studio144|扭曲|倾斜拉伸|0.800|Motion
studio145|遮罩|倾斜拉开|2.000|Motion
studio146|模糊|倾斜模糊|0.800|Light
studio147|故障|像素冲屏|0.800|Graphic
studio148|光影|光束|0.500|Light
studio149|故障|全息投影|0.400|Light
studio150|运镜|六边形变焦|1.000|Motion
studio151|扭曲|冲屏扭曲|0.900|Motion
studio152|分割|几何分割|0.500|Graphic
studio153|遮罩|几何滑动|1.000|Graphic
studio154|分割|分屏下滑|0.900|Graphic
studio155|分割|前后对比|1.200|Graphic
studio156|拍摄|剧烈摇晃|0.900|Motion
studio157|幻灯片|卡片弹出|1.000|Motion
studio158|光影|发光变焦|1.000|Light
studio159|叠化|叠化扭曲|0.500|Motion
studio160|综艺|可爱爆炸|0.800|Graphic
studio161|综艺|可爱龙龙|1.000|Graphic
studio162|综艺|吃掉|0.900|Graphic
studio163|幻灯片|后台切换|0.800|Motion
studio164|扭曲|向上波动|5.000|Motion
studio165|拍摄|向下抖动|1.300|Motion
studio166|推移|向下拖拽|0.800|Motion
studio167|推移|向左拉屏|0.500|Motion
studio168|扭曲|向左波动|5.000|Motion
studio169|综艺|喜欢|0.500|Graphic
studio170|分割|四屏转换|1.000|Graphic
studio171|分割|四格展开|0.500|Graphic
studio172|胶片|回忆|0.500|Light
studio173|胶片|回忆 II|0.500|Light
studio174|胶片|回忆拉屏|1.000|Motion
studio175|胶片|回忆拉屏 II|0.700|Motion
studio176|运镜|图片放大|1.000|Motion
studio177|分割|圆形分割|1.500|Graphic
studio178|立体|圆盘旋转|0.700|Motion
studio179|综艺|圣诞光斑|1.030|Light
studio180|综艺|圣诞光斑II|1.030|Light
studio181|综艺|圣诞树|0.700|Graphic
studio182|综艺|圣诞礼盒|1.500|Graphic
studio183|胶片|复古叠影|1.000|Light
studio184|胶片|复古放映 II|1.000|Light
studio185|胶片|复古漏光|0.800|Light
studio186|胶片|复古漏光 II|0.600|Light
studio187|胶片|复古胶片|1.000|Light
studio188|MG|多层环形|1.500|Graphic
studio189|分割|多屏定格|0.800|Graphic
studio190|立体|大圆盘|0.800|Motion
studio191|扭曲|大波浪|0.833|Motion
studio192|幻灯片|字母拼贴|1.000|Graphic
studio193|光影|射灯|1.600|Light
studio194|综艺|小喇叭|0.500|Graphic
studio195|综艺|小恶魔|1.000|Graphic
studio196|推移|左移弹动|0.800|Motion
studio197|运镜|幻影|0.800|Motion
studio198|运镜|幻觉|1.000|Motion
studio199|综艺|开心|0.500|Graphic
studio200|运镜|弹出|0.900|Motion
studio201|光影|弹动发光|0.800|Light
studio202|故障|彩色像素|0.500|Graphic
studio203|推移|彩色滑片|1.500|Graphic
studio204|幻灯片|往上翻页|1.040|Motion
studio205|拍摄|微抖动|1.500|Motion
studio206|叠化|心形叠化|1.000|Graphic
studio207|遮罩|快涂擦除|0.500|Organic
studio208|运镜|快速缩放|1.000|Motion
studio209|光影|快速震闪|1.000|Light
studio210|拍摄|快门|0.500|Light
studio211|光影|惊悚屏闪|1.000|Graphic
studio212|运镜|手机屏放大|2.000|Motion
studio213|光影|扫光|0.500|Light
studio214|扭曲|扭曲弹动|1.000|Motion
studio215|扭曲|扭曲旋入|1.000|Motion
studio216|叠化|扭曲溶解|1.000|Organic
studio217|运镜|扭转弹动|1.500|Motion
studio218|拍摄|抖动放大|0.800|Motion
studio219|拍摄|抖动缩小|0.700|Motion
studio220|拍摄|抖动缩小  II|1.000|Motion
studio221|幻灯片|折痕胶带|1.000|Graphic
studio222|MG|抽象前景|0.500|Graphic
studio223|MG|抽象前景 II|0.500|Graphic
studio224|遮罩|拉开|0.600|Motion
studio225|推移|拉框入屏|1.000|Motion
studio226|拍摄|拍摄器 II|0.900|Light
studio227|拍摄|拍摄器 III|0.800|Light
studio228|分割|挤压分屏|0.830|Motion
studio229|运镜|推近 II|0.900|Motion
studio230|运镜|推远 II|1.000|Motion
studio231|拍摄|摄像机|0.500|Light
studio232|拍摄|摇晃描边|1.000|Motion
studio233|拍摄|摇晃震动|1.300|Motion
studio234|拍摄|摇镜|0.700|Motion
studio235|纸与笔|撕纸|0.500|Organic
studio236|纸与笔|撕纸掉落|1.200|Organic
studio237|拍摄|收缩抖动|1.000|Motion
studio238|推移|放大左移|1.300|Motion
studio239|拍摄|放大镜|0.700|Motion
studio240|故障|故障扫描|1.000|Light
studio241|模糊|故障模糊|0.700|Light
studio242|故障|数字矩阵|1.000|Light
studio243|模糊|斜向模糊|0.800|Light
studio244|光影|斜向闪光|0.700|Light
studio245|幻灯片|斜线翻页|0.700|Motion
studio246|幻灯片|新篇章|0.800|Light
studio247|幻灯片|新篇章 II|1.600|Light
studio248|分割|方形分割|0.500|Graphic
studio249|运镜|方形变焦|1.000|Motion
studio250|模糊|方形模糊|1.000|Light
studio251|模糊|方形模糊 II|1.000|Light
studio252|立体|方片翻转|1.100|Graphic
studio253|模糊|旋焦|0.500|Light
studio254|立体|旋转圆球|0.800|Motion
studio255|立体|旋转圆盘|1.000|Motion
studio256|立体|旋转圆盘 II|1.000|Motion
studio257|拍摄|旋转快门|1.000|Graphic
studio258|运镜|旋转拨盘|1.000|Motion
studio259|模糊|旋转模糊|1.200|Light
studio260|立体|旋转穿越|1.800|Motion
studio261|立体|旋转纵深|0.900|Motion
studio262|幻灯片|旋转翻页|0.800|Motion
studio263|拍摄|旋转震动|0.600|Motion
studio264|特效|无缝撕裂|1.500|Organic
studio265|立体|无限穿越 I|1.600|Motion
studio266|立体|无限穿越 II|1.600|Motion
studio267|幻灯片|日历转场|2.000|Graphic
studio268|胶片|旧胶片|0.500|Light
studio269|胶片|旧胶片 II|0.500|Light
studio270|胶片|时光穿梭|1.100|Motion
studio271|光影|星光|1.500|Light
studio272|叠化|星光叠化|0.800|Light
studio273|光影|星光炸开|1.300|Light
studio274|光影|星星 III|0.500|Graphic
studio275|光影|星星变焦|1.000|Graphic
studio276|扭曲|星星吸入|1.000|Graphic
studio277|模糊|星星模糊|0.800|Light
studio278|光影|春日光斑|1.000|Light
studio279|叠化|暧昧光晕|0.800|Light
studio280|模糊|曝光拉丝|2.000|Light
studio281|拍摄|曝光摇镜|0.700|Light
studio282|光影|未来光谱|0.800|Light
studio283|光影|未来光谱II|0.800|Light
studio284|模糊|条形模糊|1.000|Light
studio285|模糊|模糊放大|1.000|Light
studio286|模糊|模糊细闪|1.170|Light
studio287|模糊|模糊缩小|1.200|Light
studio288|分割|横向分屏|1.000|Motion
studio289|推移|横向滑动|1.530|Motion
studio290|拍摄|横向震动|1.000|Motion
studio291|运镜|横条挤压|1.200|Motion
studio292|模糊|横移模糊|0.800|Light
studio293|自然|樱花飞舞|2.000|Organic
studio294|扭曲|水滴|0.500|Organic
studio295|扭曲|水滴 II|0.900|Organic
studio296|扭曲|水滴 III|1.100|Organic
studio297|叠化|水滴溶解|1.000|Organic
studio298|运镜|汇聚|1.000|Motion
studio299|模糊|泡泡模糊|1.000|Light
studio300|光影|波光粼粼|1.167|Light
studio301|扭曲|波动|0.500|Motion
studio302|扭曲|波动 II|0.400|Motion
studio303|故障|波动故障|0.600|Light
studio304|纸与笔|泼墨晕染|0.700|Organic
studio305|光影|流光|1.000|Light
studio306|纸与笔|涂鸦放大|1.500|Motion
studio307|叠化|溶解推进|0.806|Motion
studio308|推移|滑动压迫感|2.000|Motion
studio309|推移|滑动弹出|1.000|Motion
studio310|推移|滑动放大|1.000|Motion
studio311|幻灯片|滑块拼贴|1.500|Graphic
studio312|立体|滚动立方|0.733|Motion
studio313|扭曲|漩涡扭曲|0.700|Motion
studio314|纸与笔|漫画撕纸|0.800|Organic
studio315|自然|火焰湍流|1.000|Organic
studio316|光影|炫光|0.500|Light
studio317|光影|炫光 II|0.500|Light
studio318|光影|炫光 III|0.500|Light
studio319|光影|炫光弹动|1.000|Light
studio320|光影|炫光扫描|1.467|Light
studio321|光影|炫光扭动|0.700|Light
studio322|综艺|炸弹|0.500|Graphic
studio323|光影|烟花光斑|2.000|Light
studio324|叠化|烟雾弹|1.400|Organic
studio325|故障|热成像|1.000|Light
studio326|自然|燃烧|0.500|Organic
studio327|自然|燃烧 II|0.500|Organic
studio328|自然|燃烧 III|0.500|Organic
studio329|综艺|爆米花|0.500|Graphic
studio330|光影|爆闪|1.000|Light
studio331|光影|爆闪 II|0.600|Light
studio332|综艺|爱心冲击|1.500|Graphic
studio333|模糊|爱心模糊|0.600|Light
studio334|综艺|爱心气球|1.000|Graphic
studio335|综艺|爱心软糖|1.500|Graphic
studio336|遮罩|爱心遮罩|2.000|Graphic
studio337|运镜|环回推近|1.533|Motion
studio338|故障|环形色散|0.900|Light
studio339|扭曲|玻璃破碎|1.000|Organic
studio340|扭曲|玻璃破碎 II|1.000|Organic
studio341|模糊|珠光模糊|1.000|Light
studio342|综艺|生气|0.500|Light
studio343|自然|电光|1.000|Light
studio344|自然|电光 II|1.300|Light
studio345|自然|电流|1.167|Light
studio346|扭曲|畸变回弹|2.000|Motion
studio347|遮罩|百叶窗 II|0.800|Graphic
studio348|拍摄|相机缩小|2.000|Motion
studio349|幻灯片|相片切换|0.700|Motion
studio350|幻灯片|相片拼贴|0.600|Graphic
studio351|综艺|礼物落下|2.000|Graphic
studio352|立体|空间上移|0.500|Motion
studio353|立体|空间弹动|1.000|Motion
studio354|立体|空间弹动 II|1.000|Motion
studio355|立体|空间弹动 III|1.000|Motion
studio356|立体|空间弹动 IV|1.000|Motion
studio357|立体|空间旋转|1.000|Motion
studio358|立体|空间旋转 II|1.000|Motion
studio359|立体|空间旋转 III|1.000|Motion
studio360|立体|空间翻转|1.200|Motion
studio361|立体|空间翻转 II|1.200|Motion
studio362|立体|空间跳跃|0.633|Motion
studio363|立体|穿越|1.000|Motion
studio364|立体|穿越 II|1.000|Motion
studio365|立体|穿越 III|0.800|Motion
studio366|立体|立体旋转|1.000|Motion
studio367|立体|立体翻转|0.800|Motion
studio368|幻灯片|立体翻页|0.800|Motion
studio369|幻灯片|立体翻页 II|0.800|Motion
studio370|立体|立方旋转|1.000|Motion
studio371|扭曲|竖向拉伸|1.000|Motion
studio372|模糊|竖移模糊|0.600|Light
studio373|纸与笔|笔迹涂抹|2.000|Organic
studio374|胶片|粉色反转片|0.800|Light
studio375|自然|红包雨|1.500|Graphic
studio376|推移|纵向滑动|1.330|Motion
studio377|纸与笔|纸团|0.700|Graphic
studio378|幻灯片|翻书转场|1.600|Motion
studio379|立体|翻转冲屏|1.200|Motion
studio380|幻灯片|翻页 II|0.900|Motion
studio381|光影|聚光灯|1.100|Light
studio382|胶片|胶卷滑动|2.000|Light
studio383|胶片|胶片切闪|1.330|Light
studio384|胶片|胶片定格|1.000|Light
studio385|胶片|胶片擦除|0.800|Organic
studio386|胶片|胶片融化|0.700|Organic
studio387|胶片|胶片闪光|1.000|Light
studio388|故障|色块故障|3.000|Light
studio389|故障|色差故障|1.000|Light
studio390|叠化|色彩溶解 IV|0.800|Organic
studio391|叠化|色彩溶解 V|0.800|Organic
studio392|胶片|色彩负片|2.000|Light
studio393|故障|色散晃镜|0.600|Motion
studio394|故障|色散波纹|1.000|Motion
studio395|故障|色散漩涡|0.800|Motion
studio396|故障|色散闪烁|0.800|Light
studio397|故障|色散闪烁 II|0.700|Light
studio398|纸与笔|草图转场|1.000|Organic
studio399|光影|荧光爆闪|0.800|Light
studio400|立体|菱格翻转|1.450|Graphic
studio401|光影|蓝光扫描|1.000|Light
studio402|胶片|蓝色反转片|0.800|Light
studio403|光影|虹光旋入|1.000|Light
studio404|扭曲|融化|1.000|Organic
studio405|扭曲|融化 II|1.000|Organic
studio406|幻灯片|课本转场|1.600|Graphic
studio407|胶片|负片下滑|0.600|Light
studio408|故障|赛博马赛克|2.000|Light
studio409|综艺|超赞|0.500|Graphic
studio410|MG|边框切换|2.000|Graphic
studio411|扭曲|运镜压缩|2.000|Motion
studio412|扭曲|迷幻波纹|1.000|Motion
studio413|故障|迷幻频闪|1.000|Light
studio414|故障|透镜故障|0.500|Light
studio415|推移|重叠上滑|1.200|Motion
studio416|综艺|金币祝福|1.500|Graphic
studio417|自然|金沙|1.740|Light
studio418|光影|金色光斑|0.800|Light
studio419|综艺|钱兔无量|1.500|Graphic
studio420|运镜|镜头速移|0.567|Motion
studio421|拍摄|长曝光|1.000|Light
studio422|光影|闪光灯|1.000|Light
studio423|光影|闪光灯 II|1.900|Light
studio424|光影|闪光灯 III|0.800|Light
studio425|光影|闪动光斑|0.500|Light
studio426|光影|闪动光斑 II|1.000|Light
studio427|叠化|闪回|0.200|Light
studio428|故障|闪屏故障|1.000|Light
studio429|叠化|闪黑 II|0.600|Light
studio430|综艺|闹钟|0.500|Graphic
studio431|自然|雨刷转场|2.000|Graphic
studio432|叠化|雪花叠化|3.000|Organic
studio433|自然|雪花四散|2.000|Organic
studio434|自然|雪花环绕|2.000|Organic
studio435|自然|雪雾|1.700|Organic
studio436|拍摄|震动 II|1.000|Motion
studio437|拍摄|震动缩小|1.100|Motion
studio438|光影|霓虹闪光|0.600|Light
studio439|光影|霓虹闪光 II|0.500|Light
studio440|MG|顺时针三角|1.500|Graphic
studio441|自然|飘雪|2.000|Organic
studio442|自然|飘雪 II|2.000|Organic
studio443|故障|马赛克 II|0.800|Graphic
studio444|故障|马赛克III|1.000|Graphic
studio445|扭曲|鱼眼|0.800|Motion
studio446|扭曲|鱼眼 II|0.800|Motion
studio447|扭曲|鱼眼 III|1.333|Motion
studio448|扭曲|鱼眼波纹|0.600|Motion
studio449|综艺|鸿运四叶草|2.000|Graphic
studio450|遮罩|黑板擦除|2.000|Organic
studio451|拍摄|黑白摇镜|0.700|Motion
studio452|胶片|黑色反转片|0.800|Light
"""
}
