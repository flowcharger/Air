/** Some system calls want a null where their types say otherwise. */
export function nothing<T>(): T {
  return null as unknown as T;
}
