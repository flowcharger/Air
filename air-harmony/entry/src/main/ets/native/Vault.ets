// Saved passwords. The file is sealed with AES-256-GCM; the key is made inside HUKS, the system's key store, and never
// leaves it (the same idea as the Android Keystore version).
import huks from '@ohos.security.huks';
import cryptoFramework from '@ohos.security.cryptoFramework';
import { Login, Logins } from '../core/Logins';
import { Files } from './Files';

const ALIAS = 'air_vault_v1';

export class Vault {
  readonly logins: Logins = new Logins();
  /** False when there is a file that could not be opened: then nothing is ever written over it. */
  ready: boolean = false;
  private path: string = `${Files.root}/data/vault.bin`;
  private chain: Promise<void> = Promise.resolve();

  private common(purpose: huks.HuksKeyPurpose): huks.HuksParam[] {
    return [
      { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
      { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
      { tag: huks.HuksTag.HUKS_TAG_PURPOSE, value: purpose },
      { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
      { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM }
    ];
  }

  private async ensureKey(): Promise<void> {
    let there = false;
    try {
      there = await huks.isKeyItemExist(ALIAS, { properties: [] });
    } catch (e) {
      there = false;
    }
    if (!there) {
      await huks.generateKeyItem(ALIAS, {
        properties: this.common(huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT | huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT)
      });
    }
  }

  private static readonly AAD: Uint8Array = new Uint8Array([65, 105, 114, 86, 97, 117, 108, 116]);

  private async seal(plain: Uint8Array): Promise<Uint8Array> {
    await this.ensureKey();
    const nonce = cryptoFramework.createRandom().generateRandomSync(12).data;
    const p = this.common(huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT);
    p.push({ tag: huks.HuksTag.HUKS_TAG_NONCE, value: nonce });
    p.push({ tag: huks.HuksTag.HUKS_TAG_ASSOCIATED_DATA, value: Vault.AAD });
    const sealed = await this.session(p, plain);
    const out = new Uint8Array(12 + sealed.length);
    out.set(nonce, 0);
    out.set(sealed, 12);
    return out;
  }

  private async open(data: Uint8Array): Promise<Uint8Array> {
    const p = this.common(huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT);
    p.push({ tag: huks.HuksTag.HUKS_TAG_NONCE, value: data.slice(0, 12) });
    p.push({ tag: huks.HuksTag.HUKS_TAG_ASSOCIATED_DATA, value: Vault.AAD });
    p.push({ tag: huks.HuksTag.HUKS_TAG_AE_TAG, value: data.slice(data.length - 16) });
    return this.session(p, data.slice(12, data.length - 16));
  }

  /** HUKS takes at most 64 KB at a time. */
  private async session(properties: huks.HuksParam[], input: Uint8Array): Promise<Uint8Array> {
    const s = await huks.initSession(ALIAS, { properties: properties });
    const step = 60000;
    const parts: Uint8Array[] = [];
    let at = 0;
    try {
      while (input.length - at > step) {
        const r = await huks.updateSession(s.handle, { properties: properties, inData: input.slice(at, at + step) });
        if (r.outData) {
          parts.push(r.outData);
        }
        at += step;
      }
      const end = await huks.finishSession(s.handle, { properties: properties, inData: input.slice(at) });
      if (end.outData) {
        parts.push(end.outData);
      }
    } catch (e) {
      huks.abortSession(s.handle, { properties: properties }).catch(() => {});
      throw new Error('The key store refused');
    }
    let size = 0;
    parts.forEach((x: Uint8Array) => {
      size += x.length;
    });
    const out = new Uint8Array(size);
    let o = 0;
    parts.forEach((x: Uint8Array) => {
      out.set(x, o);
      o += x.length;
    });
    return out;
  }

  async load(): Promise<void> {
    if (!Files.exists(this.path)) {
      this.ready = true;
      return;
    }
    try {
      const text = Files.decode(await this.open(Files.bytes(this.path)));
      this.logins.list = JSON.parse(text) as Login[];
      this.ready = true;
    } catch (e) {
      console.error('Air: the password file could not be opened');
    }
  }

  save(): Promise<void> {
    this.chain = this.chain.then(async (): Promise<void> => {
      if (!this.ready) {
        return;
      }
      try {
        const sealed = await this.seal(new Uint8Array(Files.encode(JSON.stringify(this.logins.list))));
        Files.write(this.path, sealed.buffer as ArrayBuffer);
      } catch (e) {
        console.error('Air: the password file could not be saved');
      }
    });
    return this.chain;
  }
}
