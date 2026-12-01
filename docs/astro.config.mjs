// @ts-check
import { defineConfig } from "astro/config";
import starlight from "@astrojs/starlight";
import avurasoftTheme from "@avurasoft/starlight-theme";

// Deployed to GitHub Pages, served at https://docs.avurasoft.com/package-tool/.
// Styling, fonts and navigation behavior come from @avurasoft/starlight-theme, shared by every AvuraSoft docs site.
export default defineConfig({
	site: "https://docs.avurasoft.com",
	base: "/package-tool",
	integrations: [
		starlight({
			title: "pkgtool",
			description: "Publish a Luau package to Wally, pesde, Ember and Forest from a single typed manifest.",
			logo: { src: "./src/assets/logo.svg", alt: "" },
			social: [{ icon: "github", label: "GitHub", href: "https://github.com/AvuraSoft/package-tool" }],
			editLink: {
				baseUrl: "https://github.com/AvuraSoft/package-tool/edit/main/docs/",
			},
			lastUpdated: true,
			plugins: [
				avurasoftTheme({
					disclaimer:
						"pkgtool is an independent project. It is not affiliated with, endorsed by, or sponsored by Roblox Corporation, the Luau or Lute projects, or any package manager it supports (including Wally, pesde, Ember and Forest). All names used herein are for identification purposes only and may be trademarks of their respective owners.",
				}),
			],
			sidebar: [
				{ label: "Getting Started", items: [{ autogenerate: { directory: "getting-started" } }] },
				{ label: "Commands", items: [{ autogenerate: { directory: "commands" } }] },
				{ label: "Manifest", items: [{ autogenerate: { directory: "manifest" } }] },
				{ label: "Guides", items: [{ autogenerate: { directory: "guides" } }] },
				{ label: "Contributing", items: [{ autogenerate: { directory: "contributing" } }] },
			],
		}),
	],
});
