export const title = Promise.resolve("Shelf").catch((failure: Error) => failure.message);
