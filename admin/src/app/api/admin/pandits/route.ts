import { NextRequest } from 'next/server';
import { savePandit } from '@/lib/pandit-admin';

export const POST = (request: NextRequest) => savePandit(request);
