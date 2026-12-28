import { defineConfig } from "cf/config";

export default defineConfig({
	worker: {
		name: "umarell",
		compatibilityDate: "2026-12-18",
		// A deploy applies this file over the dashboard: without these keys it turns the workers.dev URLs back on
		domains: ["umarell.filippoliverani.com"],
		workersDev: false,
		previewUrls: false,
	},
});
