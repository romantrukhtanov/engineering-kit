import { useState } from "react";

export function useCount(enabled: boolean) {
  if (enabled) {
    const [count] = useState(0);
    return count;
  }
  return 0;
}
