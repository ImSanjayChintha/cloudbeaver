/*
 * CloudBeaver - Cloud Database Manager
 * Copyright (C) 2020-2025 DBeaver Corp and others
 *
 * Licensed under the Apache License, Version 2.0.
 * you may not use this file except in compliance with the License.
 */

/// <reference types="node" />

import { fileURLToPath } from 'node:url';

import { defineConfig, UserConfig } from 'vite';

import { baseConfigurationPlugin } from '@cloudbeaver/product-base';

import packageJson from './package.json';

/** Default API backend for local Vite; override with `$env:server="https://..."` (PowerShell). */
const DEFAULT_API_SERVER = 'https://cloudbeaver-25227474681.europe-southwest1.run.app';

function toWsTarget(httpTarget: string): string {
  return httpTarget.replace(/^http/i, 'ws');
}

export default defineConfig(
  ({ mode }): UserConfig => {
    const apiServer = (process.env['server'] || DEFAULT_API_SERVER).replace(/\/$/, '');

    return {
      base: './',

      resolve: {
        alias: [
          {
            find: '@cloudbeaver/core-blocks/module',
            replacement: fileURLToPath(new URL('../core-blocks/src/module.ts', import.meta.url)),
          },
          {
            find: '@cloudbeaver/core-blocks',
            replacement: fileURLToPath(new URL('../core-blocks/src/index.ts', import.meta.url)),
          },
        ],
      },

      plugins: [
        baseConfigurationPlugin(mode, packageJson),
      ],

      server: {
        port: 8080,

        proxy: {
          '/api': {
            target: apiServer,
            changeOrigin: true,
            secure: true,
          },

          '/api/ws': {
            target: toWsTarget(apiServer),
            ws: true,
            changeOrigin: true,
            secure: true,
          },

          '/auth-external': {
            target: apiServer,
            changeOrigin: true,
            secure: true,
          },
        },
      },
    };
  },
);
