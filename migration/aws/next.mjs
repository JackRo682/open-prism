import path from "node:path"
export default {
  output: 'standalone',
  poweredByHeader: false,
  webpack(config, {webpack}) {
    config.plugins.push(new webpack.NormalModuleReplacementPlugin(/^cloudflare:workers$/,path.resolve('migration/aws/bindings.mjs')))
    return config
  }
}
