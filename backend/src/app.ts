import cors, { CorsOptions } from 'cors';
import express from 'express';
import helmet from 'helmet';
import swaggerUi from 'swagger-ui-express';
import { config } from './config/env';
import { openApiSpec } from './docs/openapi';
import { errorHandler } from './middlewares/errorHandler';
import { notFoundHandler } from './middlewares/notFoundHandler';
import apiRouter from './routes';

function buildCorsOptions(): CorsOptions {
  if (config.corsOrigins.length > 0) {
    const allowed = new Set(config.corsOrigins);
    return {
      origin(origin, callback) {
        if (!origin || allowed.has(origin)) {
          callback(null, true);
          return;
        }
        callback(null, false);
      },
      exposedHeaders: ['Content-Disposition'],
    };
  }

  if (config.nodeEnv === 'production') {
    return {
      origin: false,
      exposedHeaders: ['Content-Disposition'],
    };
  }

  return {
    exposedHeaders: ['Content-Disposition'],
  };
}

export function createApp() {
  const app = express();

  if (config.trustProxy !== false) {
    app.set('trust proxy', config.trustProxy);
  }

  app.use(
    helmet({
      contentSecurityPolicy: false,
      crossOriginResourcePolicy: { policy: 'cross-origin' },
    }),
  );
  app.use(cors(buildCorsOptions()));
  app.use(express.json({ limit: '2mb' }));

  if (config.enableOpenApiDocs) {
    app.get('/api/v1/openapi.json', (_req, res) => {
      res.json(openApiSpec);
    });
    app.use('/api/v1/docs', swaggerUi.serve, swaggerUi.setup(openApiSpec));
  }

  app.use('/api/v1', apiRouter);

  app.use(notFoundHandler);
  app.use(errorHandler);

  return app;
}
