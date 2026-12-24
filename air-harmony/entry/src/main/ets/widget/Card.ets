// The home-screen widget: search, a private tab, and the first four bookmarks.
let store = new LocalStorage();

@Entry(store)
@Component
struct Card {
  @LocalStorageProp('name0') name0: string = '';
  @LocalStorageProp('name1') name1: string = '';
  @LocalStorageProp('name2') name2: string = '';
  @LocalStorageProp('name3') name3: string = '';
  @LocalStorageProp('url0') url0: string = '';
  @LocalStorageProp('url1') url1: string = '';
  @LocalStorageProp('url2') url2: string = '';
  @LocalStorageProp('url3') url3: string = '';

  private go(url: string): void {
    postCardAction(this, { 'action': 'router', 'abilityName': 'EntryAbility', 'params': { 'airOpen': url } });
  }

  @Builder
  site(name: string, url: string) {
    Column({ space: 6 }) {
      if (url) {
        Text(name ? name.substring(0, 1).toUpperCase() : 'A').fontSize(18).fontWeight(FontWeight.Bold).fontColor('#FFFFFF').width(42).height(42)
          .textAlign(TextAlign.Center).borderRadius(14).backgroundColor('#6C71F5')
        Text(name).fontSize(11).fontColor($r('app.color.card_text')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }.layoutWeight(1).onClick(() => {
      if (url) {
        this.go(url);
      }
    })
  }

  build() {
    Column({ space: 14 }) {
      Row({ space: 10 }) {
        Row({ space: 10 }) {
          Image($r('app.media.ic_logo')).width(22).height(22)
          Text('Search or URL').fontSize(14).fontColor($r('app.color.card_hint'))
        }.layoutWeight(1).height(42).padding({ left: 14 }).borderRadius(21).backgroundColor($r('app.color.card_field')).onClick(() => this.go('air://search'))

        Image($r('app.media.ic_eye_off')).width(22).height(22).fillColor($r('app.color.card_text')).margin(10).onClick(() => this.go('air://private'))
      }.width('100%')

      Row() {
        if (this.url0) {
          this.site(this.name0, this.url0)
          this.site(this.name1, this.url1)
          this.site(this.name2, this.url2)
          this.site(this.name3, this.url3)
        } else {
          Text('Bookmarks you save show up here').fontSize(13).fontColor($r('app.color.card_hint')).width('100%').textAlign(TextAlign.Center)
        }
      }.width('100%')
    }.width('100%').height('100%').padding(14).justifyContent(FlexAlign.Center).backgroundColor($r('app.color.card_back'))
  }
}
