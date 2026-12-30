export function label(status: "ready" | "failed") {
  switch (status) {
    case "ready":
      return "Ready";
    case "failed":
      return "Failed";
  }
}
