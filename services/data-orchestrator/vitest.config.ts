import { mergeConfig } from "vitest/config";
import baseConfig from "../../vitest.config.base";

export default mergeConfig(baseConfig, {
  // Service-specific overrides can go here
  test: {
    typecheck: {
      tsconfig: "./tsconfig.test.json",
    },
  },
});
