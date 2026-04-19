import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import morgan from 'morgan';
import { initDb } from './database';
import authRouter from './routes/auth';
import coursesRouter from './routes/courses';
import clockinRouter from './routes/clockin';
import procurementRouter from './routes/procurement';
import analyticsRouter from './routes/analytics';
import settingsRouter from './routes/settings';
import { errorHandler, notFound } from './middleware/errorHandler';

const app = express();
const PORT = process.env.PORT || 3000;

app.use(helmet());
app.use(cors());
app.use(morgan('combined'));
app.use(express.json({ limit: '50mb' }));
app.use(express.urlencoded({ extended: true }));

// Health check
app.get('/health', (req, res) => {
  res.json({ status: 'ok', service: 'meridianops-server', timestamp: new Date().toISOString() });
});

// Routes
app.use('/api/auth', authRouter);
app.use('/api/courses', coursesRouter);
app.use('/api/clockin', clockinRouter);
app.use('/api', procurementRouter);
app.use('/api/analytics', analyticsRouter);
app.use('/api', settingsRouter);

app.use(notFound);
app.use(errorHandler);

// Initialize DB then start server
initDb();

if (process.env.NODE_ENV !== 'test') {
  app.listen(PORT, () => {
    console.log(`MeridianOps server running on port ${PORT}`);
  });
}

export default app;
