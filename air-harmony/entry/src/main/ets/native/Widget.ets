// What the home-screen widget shows. Kept apart from the browser: the widget's process starts nothing else.
import { Saved } from '../core/Library';
import { Files } from './Files';

/** What the widget shows: up to four bookmarks as "name|address". */
export function widgetData(): Record<string, string> {
  let list: Saved[] = [];
  try {
    list = JSON.parse(Files.read(`${Files.root}/data/bookmarks.json`) || '[]') as Saved[];
  } catch (e) {
    list = [];
  }
  const o: Record<string, string> = {};
  for (let i = 0; i < 4; i++) {
    o['name' + i] = i < list.length ? list[i].title.substring(0, 18) : '';
    o['url' + i] = i < list.length ? list[i].url : '';
  }
  return o;
}
