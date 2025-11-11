const path = require("path");
const slsw = require("serverless-webpack");

module.exports = {
  entry: slsw.lib.entries,
  target: "node",
  mode: "production",
  externals: [],
  resolve: {
    extensions: [".ts", ".js"],
    alias: {
      "@ingestro/aws": path.resolve(__dirname, "../../packages/aws/src"),
      "@ingestro/config": path.resolve(__dirname, "../../packages/config/src"),
      "@ingestro/logger": path.resolve(__dirname, "../../packages/logger/src"),
    },
    extensionAlias: {
      ".js": [".ts", ".js"],
    },
  },
  module: {
    rules: [
      {
        test: /\.ts$/,
        use: {
          loader: "ts-loader",
          options: {
            transpileOnly: true,
            configFile: path.resolve(__dirname, "tsconfig.json"),
          },
        },
        exclude: /node_modules/,
      },
    ],
  },
  output: {
    libraryTarget: "commonjs2",
    path: path.join(__dirname, "dist"),
    filename: "[name].js",
  },
  resolveLoader: {
    modules: ["node_modules"],
  },
};
