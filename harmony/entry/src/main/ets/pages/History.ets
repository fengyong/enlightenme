import { router, promptAction } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { CandlePalette } from '../model/CandlePalette';
import { CandleSession } from '../model/CandleSession';
import { CandleViewModel } from '../viewmodel/CandleViewModel';

/** ViewModel 放在 AppStorage 里，与首页共用同一个实例。 */
const VM_KEY: string = 'candleVm';

/** 星期表头：固定中文，**周日开头**（与 iOS 版 firstWeekday = 1 一致）。 */
const WEEKDAYS: string[] = ['日', '一', '二', '三', '四', '五', '六'];

/** 回放页路由参数：只传 id，避免把几万点的 levels 一起序列化。 */
interface PlaybackParams {
  id: string;
}

/** 日历里的一个格子。 */
interface CalendarCell {
  /** 唯一标识，用作 ForEach 的 key。 */
  key: string;
  /** 日期（0 表示空位）。 */
  day: number;
  /** 当天打卡的配色（最多 3 个）。 */
  dots: string[];
  /** 当天是否有打卡。 */
  hasCheckin: boolean;
  /** 是否是今天。 */
  isToday: boolean;
}

/** 日历的一周。 */
interface CalendarWeek {
  key: string;
  cells: CalendarCell[];
}

/**
 * 回看页。
 *
 * 结构对齐 iOS `HistoryView.swift` + `CheckInCalendarView.swift`：
 * 顶部是打卡日历，下面是会话列表。
 *
 * 与 iOS 版的**已知差异**（刻意修正，不是 bug）：
 * - iOS 版用「当月几号」算日历首行留白，导致 1 号经常落在错误的列上；
 *   鸿蒙版按「当月 1 号是星期几」对齐，日历是正确的。
 * - iOS 版靠左滑删除，鸿蒙版同时支持左滑与长按删除。
 */
@Entry
@Component
struct History {
  @State private sessions: CandleSession[] = [];
  /** 当前展示的年份。 */
  @State private year: number = 0;
  /** 当前展示的月份（1..12）。 */
  @State private month: number = 0;

  aboutToAppear(): void {
    const now: Date = new Date();
    this.year = now.getFullYear();
    this.month = now.getMonth() + 1;
    this.refreshSessions();
  }

  // MARK: - 数据

  /** 取共享的 ViewModel；取不到就临时建一个。 */
  private viewModel(): CandleViewModel {
    const vm: CandleViewModel | undefined = AppStorage.get<CandleViewModel>(VM_KEY);
    if (vm !== undefined) {
      return vm;
    }
    return new CandleViewModel();
  }

  /** 把历史记录同步到页面状态。 */
  private refreshSessions(): void {
    this.sessions = this.viewModel().sessions.slice();
  }

  /** 删除一条记录（连同录音文件），并刷新列表。 */
  private deleteSession(id: string): void {
    this.viewModel().deleteSession(id);
    this.refreshSessions();
  }

  /** 打开回放页。 */
  private openPlayback(item: CandleSession): void {
    const params: PlaybackParams = { id: item.id };
    router.pushUrl({ url: 'pages/Playback', params: params }).catch((err: BusinessError) => {
      console.error(`打开回放页失败：${err.code} ${err.message}`);
    });
  }

  /** 删除前二次确认。 */
  private confirmDelete(item: CandleSession): void {
    const buttons: promptAction.Button[] = [
      { text: '取消', color: '#8E8E93' },
      { text: '删除', color: '#C0392B' }
    ];
    this.getUIContext().getPromptAction().showDialog({
      title: '删除这条记录？',
      message: `${History.formatDateTime(item.createdAt)} 的燃烧记录与录音都会被删除。`,
      buttons: buttons
    }).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index === 1) {
        this.deleteSession(item.id);
      }
    }).catch((error: Error) => {
      console.error(`删除确认弹窗失败：${error.message}`);
    });
  }

  // MARK: - 日历

  /** 是否还能往后翻（不能翻到未来）。 */
  private canGoForward(): boolean {
    const now: Date = new Date();
    if (this.year !== now.getFullYear()) {
      return this.year < now.getFullYear();
    }
    return this.month < now.getMonth() + 1;
  }

  /** 翻月。 */
  private shiftMonth(delta: number): void {
    let year: number = this.year;
    let month: number = this.month + delta;
    while (month > 12) {
      month = month - 12;
      year = year + 1;
    }
    while (month < 1) {
      month = month + 12;
      year = year - 1;
    }
    const now: Date = new Date();
    const currentYear: number = now.getFullYear();
    const currentMonth: number = now.getMonth() + 1;
    if (year > currentYear || (year === currentYear && month > currentMonth)) {
      return;
    }
    this.year = year;
    this.month = month;
  }

  /** 当月 1 号是星期几（0 = 周日），决定日历首行留几个空位。 */
  private leadingBlanks(): number {
    return new Date(this.year, this.month - 1, 1).getDay();
  }

  /** 当月天数。 */
  private daysInMonth(): number {
    return new Date(this.year, this.month, 0).getDate();
  }

  /** 某一天的打卡配色（最多 3 个，取那次燃烧的蜡烛配色）。 */
  private dotsForDay(day: number): string[] {
    const dots: string[] = [];
    const start: number = new Date(this.year, this.month - 1, day).getTime();
    const end: number = new Date(this.year, this.month - 1, day + 1).getTime();
    for (let i: number = 0; i < this.sessions.length; i++) {
      const item: CandleSession = this.sessions[i];
      if (item.checkin === undefined) {
        continue;
      }
      if (item.createdAt >= start && item.createdAt < end) {
        dots.push(CandlePalette.palette(item.paletteID).swatch());
        if (dots.length >= 3) {
          break;
        }
      }
    }
    return dots;
  }

  /** 构造某一天的日历格子。 */
  private buildDayCell(day: number, key: string): CalendarCell {
    const dots: string[] = this.dotsForDay(day);
    const now: Date = new Date();
    const isToday: boolean = now.getFullYear() === this.year &&
      now.getMonth() + 1 === this.month && now.getDate() === day;
    return {
      key: key,
      day: day,
      dots: dots,
      hasCheckin: dots.length > 0,
      isToday: isToday
    };
  }

  /** 把当月拆成一周一周的格子。 */
  private calendarWeeks(): CalendarWeek[] {
    const leading: number = this.leadingBlanks();
    const days: number = this.daysInMonth();
    const cells: CalendarCell[] = [];
    for (let i: number = 0; i < leading; i++) {
      cells.push({
        key: `${this.year}${this.month}b${i}`,
        day: 0,
        dots: [],
        hasCheckin: false,
        isToday: false
      });
    }
    for (let day: number = 1; day <= days; day++) {
      cells.push(this.buildDayCell(day, `${this.year}${this.month}d${day}`));
    }
    while (cells.length % 7 !== 0) {
      cells.push({
        key: `${this.year}${this.month}t${cells.length}`,
        day: 0,
        dots: [],
        hasCheckin: false,
        isToday: false
      });
    }
    const weeks: CalendarWeek[] = [];
    for (let i: number = 0; i < cells.length; i += 7) {
      weeks.push({ key: cells[i].key, cells: cells.slice(i, i + 7) });
    }
    return weeks;
  }

  /** 日期文字颜色：有记录更亮，没记录压暗，但都保证对比度 ≥ 4.5:1。 */
  private dayTextColor(cell: CalendarCell): string {
    if (cell.isToday) {
      return '#FFFFFF';
    }
    if (cell.hasCheckin) {
      return 'rgba(255,255,255,0.85)';
    }
    return 'rgba(255,255,255,0.6)';
  }

  // MARK: - 文本

  /** 「2026年12月11日 21:08」 */
  private static formatDateTime(timestamp: number): string {
    const date: Date = new Date(timestamp);
    return `${date.getFullYear()}年${date.getMonth() + 1}月${date.getDate()}日 ` +
      `${History.pad2(date.getHours())}:${History.pad2(date.getMinutes())}`;
  }

  /** 「MM:SS」 */
  private static formatDuration(seconds: number): string {
    const total: number = Math.max(0, Math.floor(seconds));
    return `${History.pad2(Math.floor(total / 60))}:${History.pad2(total % 60)}`;
  }

  private static pad2(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }

  // MARK: - 视图

  build() {
    Column() {
      // 顶栏
      Row() {
        Text('回放记录')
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
            router.back();
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 16, bottom: 12 })

      List() {
        ListItem() {
          this.calendarPanel()
        }

        if (this.sessions.length === 0) {
          ListItem() {
            this.emptyState()
          }
        } else {
          ForEach(this.sessions, (item: CandleSession) => {
            ListItem() {
              this.sessionRow(item)
            }
            .swipeAction({
              end: {
                builder: () => {
                  this.deleteSwipeItem(item)
                },
                actionAreaDistance: 72,
                onAction: () => {
                  this.confirmDelete(item);
                }
              }
            })
          }, (item: CandleSession) => item.id)
        }
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
  }

  /** 顶部打卡日历。 */
  @Builder
  calendarPanel() {
    Column({ space: 10 }) {
      // 月份标题 + 翻页
      Row() {
        Text(`${this.year}年${this.month}月`)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
        Blank()
        Text('‹')
          .fontSize(22)
          .fontColor('rgba(255,255,255,0.7)')
          .width(32)
          .height(32)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.shiftMonth(-1);
          })
        Text('›')
          .fontSize(22)
          .fontColor(this.canGoForward() ? 'rgba(255,255,255,0.7)' : 'rgba(255,255,255,0.6)')
          .width(32)
          .height(32)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            if (this.canGoForward()) {
              this.shiftMonth(1);
            }
          })
      }
      .width('100%')

      // 星期表头
      Row() {
        ForEach(WEEKDAYS, (label: string) => {
          Text(label)
            .fontSize(12)
            .fontColor('rgba(255,255,255,0.6)')
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
        }, (label: string) => label)
      }
      .width('100%')

      // 日期网格
      Column({ space: 4 }) {
        ForEach(this.calendarWeeks(), (week: CalendarWeek) => {
          Row() {
            ForEach(week.cells, (cell: CalendarCell) => {
              this.dayCell(cell)
            }, (cell: CalendarCell) => cell.key)
          }
          .width('100%')
        }, (week: CalendarWeek) => week.key)
      }
      .width('100%')

      Text('有打卡的日子会亮起小圆点；长按记录可删除。')
        .fontSize(12)
        .fontColor('rgba(255,255,255,0.6)')
        .width('100%')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 4, bottom: 16 })
  }

  /** 单个日期格。 */
  @Builder
  dayCell(cell: CalendarCell) {
    Column({ space: 2 }) {
      // 空位（当月 1 号之前的空星期、月末补位）不显示数字。
      Text(cell.day === 0 ? '' : `${cell.day}`)
        .fontSize(13)
        .fontWeight(cell.isToday ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.dayTextColor(cell))
        .width(24)
        .height(20)
        .textAlign(TextAlign.Center)
        .backgroundColor(cell.isToday ? 'rgba(255,255,255,0.16)' : 'rgba(0,0,0,0)')
      Row({ space: 2 }) {
        ForEach(cell.dots, (color: string, index: number) => {
          Circle()
            .width(5)
            .height(5)
            .fill(color)
          // ⚠️ key 不能用颜色本身：同一天用同一配色打卡两次会有两个相同 key，
          // 框架会按「同 key 即同一元素」处理，圆点会少一个。用位置拼出唯一 key。
        }, (color: string, index: number) => `${cell.key}dot${index}`)
      }
      .height(6)
    }
    .layoutWeight(1)
  }

  /** 一条会话记录。 */
  @Builder
  sessionRow(item: CandleSession) {
    Row({ space: 12 }) {
      Text(item.checkin !== undefined ? '📷' : '🔥')
        .fontSize(20)
        .width(28)
        .textAlign(TextAlign.Center)
      Column({ space: 4 }) {
        Text(History.formatDateTime(item.createdAt))
          .fontSize(15)
          .fontColor('#FFFFFF')
        Text(`时长 ${History.formatDuration(item.duration)}`)
          .fontSize(12)
          .fontColor('rgba(255,255,255,0.7)')
      }
      .alignItems(HorizontalAlign.Start)
      Blank()
      if (item.audioFileName !== undefined && item.audioFileName.length > 0) {
        Text('📶')
          .fontSize(16)
          .fontColor('rgba(255,255,255,0.7)')
      }
      Text('›')
        .fontSize(18)
        .fontColor('rgba(255,255,255,0.7)')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 12, bottom: 12 })
    .onClick(() => {
      this.openPlayback(item);
    })
    .gesture(
      LongPressGesture({ repeat: false, duration: 600 })
        .onAction(() => {
          this.confirmDelete(item);
        })
    )
  }

  /** 左滑删除时露出的按钮。 */
  @Builder
  deleteSwipeItem(item: CandleSession) {
    Column({ space: 4 }) {
      Text('删除')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        // 滑出来的按钮必须能点：只看 swipeAction 的 onAction 不够，
        // 用户习惯是「点那个红色的删除」。
        .onClick(() => {
          this.confirmDelete(item);
        })
    }
    .width(72)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#C0392B')
  }

  /** 空列表提示。 */
  @Builder
  emptyState() {
    Column({ space: 10 }) {
      Text('暂无记录')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
      Text('点燃一次蜡烛后即可在此回放。')
        .fontSize(13)
        .fontColor('rgba(255,255,255,0.75)')
    }
    .width('100%')
    .padding({ top: 60, bottom: 60 })
  }
}
