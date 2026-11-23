import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  /* Build configuration */
  eslint: {
    // ESLint enabled for build-time quality checks
    ignoreDuringBuilds: false,
  },
  typescript: {
    // TypeScript errors don't block the build - all errors fixed!
    ignoreBuildErrors: false,
  },
  images: {
    // Only hosts we actually serve images from: an open list turns /_next/image into a proxy anyone can aim at any URL
    unoptimized: false,
    remotePatterns: [
      { protocol: 'https', hostname: 'astromate.online' },
      { protocol: 'https', hostname: '*.astromate.online' },
      { protocol: 'https', hostname: 'images.unsplash.com' },
      { protocol: 'https', hostname: '*.googleusercontent.com' }, // Google sign-in profile photos
      ...(process.env.NODE_ENV === 'production' ? [] : [{ protocol: 'http' as const, hostname: 'localhost' }]),
    ],
    // Image optimization settings
    minimumCacheTTL: 60 * 60 * 24 * 7, // Cache images for 1 week
    formats: ['image/webp', 'image/avif'],
  },
  
  // Performance optimizations
  poweredByHeader: false, // Remove X-Powered-By header for security
  compress: true, // Enable gzip compression
  
  // Bundle optimization
  // swcMinify is now default in Next.js 13+
  
  // Standalone output for optimized production builds
  output: 'standalone',

  // Experimental features for performance
  experimental: {
    // Optimize package imports to tree-shake unused exports
    optimizePackageImports: [
      '@radix-ui/react-accordion',
      '@radix-ui/react-alert-dialog',
      '@radix-ui/react-avatar',
      '@radix-ui/react-checkbox',
      '@radix-ui/react-dialog',
      '@radix-ui/react-dropdown-menu',
      '@radix-ui/react-label',
      '@radix-ui/react-popover',
      '@radix-ui/react-select',
      '@radix-ui/react-separator',
      '@radix-ui/react-slot',
      '@radix-ui/react-switch',
      '@radix-ui/react-tabs',
      '@radix-ui/react-toast',
      '@radix-ui/react-tooltip',
      'lucide-react',
      'recharts',
      'date-fns',
    ],
  },
  
  // Support for CSS modules and global CSS
  sassOptions: {
    includePaths: ['./src/styles'],
  },
  
  // Headers for performance and security
  async headers() {
    return [
      {
        source: '/api/(.*)',
        headers: [
          // CORS headers for mobile app access
          {
            key: 'Access-Control-Allow-Origin',
            value: '*',
          },
          {
            key: 'Access-Control-Allow-Methods',
            value: 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
          },
          {
            key: 'Access-Control-Allow-Headers',
            value: 'Content-Type, Authorization, X-Requested-With',
          },
          {
            key: 'Access-Control-Max-Age',
            value: '86400',
          },
          // Security headers
          {
            key: 'Cache-Control',
            value: 'no-cache, no-store, must-revalidate',
          },
          {
            key: 'X-Content-Type-Options',
            value: 'nosniff',
          },
          {
            key: 'X-Frame-Options',
            value: 'DENY',
          },
          {
            key: 'X-XSS-Protection',
            value: '1; mode=block',
          }
        ],
      },
      {
        source: '/assets/(.*)',
        headers: [
          {
            key: 'Cache-Control',
            value: 'public, max-age=31536000, immutable', // Cache static assets for 1 year
          },
        ],
      },
    ];
  },
  
  // Enable webpack bundle analyzer in development
  webpack: (config, { dev, isServer }) => {
    // Fix punycode deprecation warning by aliasing to userland module
    config.resolve.alias = {
      ...config.resolve.alias,
      'punycode': 'punycode/',
      '@': require('path').resolve(__dirname, 'src'),
    };
    
    // Bundle analyzer
    if (process.env.ANALYZE === 'true') {
      const BundleAnalyzerPlugin = require('@next/bundle-analyzer')({
        enabled: true,
      });
      config.plugins.push(BundleAnalyzerPlugin);
    }
    
    // Production optimizations
    if (!dev && !isServer) {
      // Deterministic module IDs for consistent chunk hashes between builds
      config.optimization.moduleIds = 'deterministic';

      // Tree shaking
      config.optimization.usedExports = true;
      config.optimization.sideEffects = false;

      // Split chunks for better caching
      config.optimization.splitChunks = {
        chunks: 'all',
        cacheGroups: {
          vendor: {
            test: /[\\/]node_modules[\\/]/,
            name: 'vendors',
            chunks: 'all',
          },
        },
      };
    }
    
    return config;
  },
};

export default nextConfig;
