class Library {
  title() {
    return "Library";
  }
}

export class Shelf extends Library {
  override title() {
    return "Shelf";
  }
}
