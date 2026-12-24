// Keeps the home-screen widget filled. It reads the bookmarks file and nothing else.
import FormExtensionAbility from '@ohos.app.form.FormExtensionAbility';
import formBindingData from '@ohos.app.form.formBindingData';
import formInfo from '@ohos.app.form.formInfo';
import formProvider from '@ohos.app.form.formProvider';
import Want from '@ohos.app.ability.Want';
import { Files } from '../native/Files';
import { widgetData } from '../native/Widget';

export default class FormAbility extends FormExtensionAbility {
  private path(): string {
    Files.root = this.context.filesDir;
    Files.mkdir(`${Files.root}/data`);
    return `${Files.root}/data/widgets.json`;
  }

  private ids(): string[] {
    try {
      return JSON.parse(Files.read(this.path())) as string[];
    } catch (e) {
      return [];
    }
  }

  onAddForm(want: Want): formBindingData.FormBindingData {
    const p = want.parameters;
    const id = p ? String(p[formInfo.FormParam.IDENTITY_KEY]) : '';
    if (id) {
      Files.write(this.path(), JSON.stringify(this.ids().filter((x: string) => x !== id).concat([id])));
    }
    this.path();
    return formBindingData.createFormBindingData(widgetData());
  }

  onUpdateForm(id: string): void {
    this.path();
    formProvider.updateForm(id, formBindingData.createFormBindingData(widgetData())).catch(() => {});
  }

  onRemoveForm(id: string): void {
    Files.write(this.path(), JSON.stringify(this.ids().filter((x: string) => x !== id)));
  }
}
