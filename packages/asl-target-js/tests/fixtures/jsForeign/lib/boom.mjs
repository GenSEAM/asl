class FixtureError extends Error {
  constructor(message) { super(message); this.name = 'FixtureError'; }
}

export function boom(why) {
  throw new FixtureError(`boom: ${why}`);
}

export async function rejectLater(why) {
  await Promise.resolve();
  throw new RangeError(`late ${why}`);
}
