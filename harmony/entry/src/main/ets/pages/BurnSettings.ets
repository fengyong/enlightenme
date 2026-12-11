import { router } from '@kit.ArkUI';
import { MiniCandle } from '../component/MiniCandle';
import { CandlePalette } from '../model/CandlePalette';
import { CandleViewModel } from '../viewmodel/CandleViewModel';

/** 可选的燃烧时长（分钟），与 iOS 版设置页一致。 */
const MINUTE_OPTIONS: number[] = [5, 10, 15, 20, 30, 45, 60, 90];

/** ViewModel 放在 AppStorage 里，设置页与首页共用同一个实例，改动即时生效。 */
const VM_KEY: string = 'candleVm';

/**
 * 燃烧设置页。
 *
 * 与 iOS `BurnSettingsView.swift` 对齐：时长选择 + 蜡烛颜色（迷你蜡烛横排）。
 * 燃烧中改时长只影响下次点燃，改颜色随时生效。
 */
@Entry
@Component
struct BurnSettings {
  @State private minuteIndex: number = 4;
  @State private paletteId: string = 'crimson';
  @State private isBurning: boolean = false;

  aboutToAppear(): void {
    const vm: CandleViewModel | undefined = AppStorage.get<CandleViewModel>(VM_KEY);
    if (vm !== undefined) {
      this.minuteIndex = BurnSettings.indexOfMinutes(vm.burnMinutes);
      this.paletteId = vm.palette.id;
      this.isBurning = vm.phase === 'burning';
    }
  }

  /** 取共享的 ViewModel；取不到就临时建一个（设置仍会写进本地设置）。 */
  private viewModel(): CandleViewModel {
    const vm: CandleViewModel | undefined = AppStorage.get<CandleViewModel>(VM_KEY);
    if (vm !== undefined) {
      return vm;
    }
    return new CandleViewModel();
  }

  private static indexOfMinutes(minutes: number): number {
    for (let i: number = 0; i < MINUTE_OPTIONS.length; i++) {
      if (MINUTE_OPTIONS[i] === minutes) {
        return i;
      }
    }
    return MINUTE_OPTIONS.indexOf(30) >= 0 ? MINUTE_OPTIONS.indexOf(30) : 0;
  }

  private close(): void {
    router.back();
  }

  build() {
    Column() {
      // 顶栏
      Row() {
        Text('设置')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
        Blank()
        Button('完成')
          .fontSize(15)
          .fontColor('#000000')
          .backgroundColor('#FF9500')
          .borderRadius(18)
          .padding({ left: 20, right: 20, top: 7, bottom: 7 })
          .onClick(() => {
            this.close();
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 16, bottom: 12 })

      Scroll() {
        Column({ space: 12 }) {
          // 燃烧时长
          Column({ space: 10 }) {
            Text('燃烧时长')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor('rgba(255,255,255,0.85)')
              .width('100%')
              .textAlign(TextAlign.Start)
            Slider({
              value: this.minuteIndex,
              min: 0,
              max: MINUTE_OPTIONS.length - 1,
              step: 1,
              style: SliderStyle.OutSet
            })
              .selectedColor('#FF9500')
              .blockColor('rgba(255,255,255,0.16)')
              .width('100%')
              .onChange((value: number) => {
                this.minuteIndex = value;
                this.viewModel().updateBurnMinutes(MINUTE_OPTIONS[value]);
              })
            Text(`${MINUTE_OPTIONS[this.minuteIndex]} 分钟`)
              .fontSize(30)
              .fontWeight(FontWeight.Normal)
              .fontFamily('HarmonyOS Sans Mono')
              .fontColor('#FF9500')
          }
          .width('100%')
          .padding(18)
          .backgroundColor('rgba(255,255,255,0.06)')
          .borderRadius(16)

          // 蜡烛颜色
          Column({ space: 14 }) {
            Text('蜡烛颜色')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor('rgba(255,255,255,0.85)')
              .width('100%')
              .textAlign(TextAlign.Start)
            Row({ space: 8 }) {
              ForEach(CandlePalette.all(), (option: CandlePalette) => {
                Column({ space: 6 }) {
                  MiniCandle({ palette: option })
                    .width('100%')
                    .height(84)
                    .opacity(option.id === this.paletteId ? 1 : 0.5)
                  Text(option.name)
                    .fontSize(12)
                    .fontColor(option.id === this.paletteId ? '#FFFFFF' : 'rgba(255,255,255,0.75)')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .layoutWeight(1)
                .onClick(() => {
                  this.paletteId = option.id;
                  this.viewModel().updatePalette(option);
                })
              }, (option: CandlePalette) => option.id)
            }
            .width('100%')
          }
          .width('100%')
          .padding(18)
          .backgroundColor('rgba(255,255,255,0.06)')
          .borderRadius(16)

          Text('左右滑动切换蜡烛；只改变蜡体颜色，火焰与光晕保持真实的烛火暖色。')
            .fontSize(13)
            .fontColor('rgba(255,255,255,0.75)')
            .lineHeight(20)
            .width('100%')

          Text(this.isBurning
            ? '正在燃烧中，时长修改将在下次点燃时生效；颜色随时可换。'
            : '修改后会自动记住，下次打开应用依然有效。')
            .fontSize(13)
            .fontColor('rgba(255,255,255,0.75)')
            .lineHeight(20)
            .width('100%')
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
  }
}
