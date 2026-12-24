// The system's own "play on" button: phone, headphones, speakers.
import AVCastPicker from '@ohos.multimedia.avCastPicker';
import { Sys } from '../native/Sys';

@Component
export struct Cast {
  build() {
    Stack() {
      if (Sys.api >= 11) {
        AVCastPicker({ normalColor: '#FFFFFF', activeColor: '#FFFFFF' }).width(24).height(24)
      }
    }.width(44).height(44)
  }
}
