import { bindings, defineConfig, exports } from "cf/config";
import * as entrypoint from "./src/index.ts" with { type: "cf-worker" };

export default defineConfig({
	worker: {
		name: "flux-sync",
		compatibilityDate: "2026-12-17",
		entrypoint,
		exports: { Hub: exports.durableObject({ storage: "sqlite" }) },
		env: {
			DB: bindings.d1({ name: "flux-sync" }),
			HUB: bindings.durableObject({ worker: "flux-sync", exportName: "Hub" }),
			LIMIT: bindings.rateLimit({ namespace: "1051", simple: { limit: 90, period: 60 } }),
			PAIR_LIMIT: bindings.rateLimit({ namespace: "1052", simple: { limit: 10, period: 60 } }),
		},
	},
});
