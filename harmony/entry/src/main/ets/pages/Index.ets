@Entry
@Component
struct Index {
  build() {
    Column() {
      Text('声波蜡烛')
        .fontSize(32)
        .fontColor('#FFFFFF')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
    .justifyContent(FlexAlign.Center)
  }
}
