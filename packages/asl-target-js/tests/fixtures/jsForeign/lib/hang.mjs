export function hang() {
  return new Promise(() => { setInterval(() => {}, 1000); });
}
