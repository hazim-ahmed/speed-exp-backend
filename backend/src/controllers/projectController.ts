import { Request, Response } from 'express';
import * as projectService from '../services/projectService';

export async function createProject(req: Request, res: Response): Promise<void> {
  const project = await projectService.createProject({ ...req.body, companyId: req.user!.companyId });
  res.status(201).json({ success: true, data: project });
}

export async function listProjects(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as { status?: 'active' | 'completed' | 'on_hold'; search?: string };
  const projects = await projectService.listProjects(q, req.user);
  res.json({ success: true, data: projects });
}

export async function getProject(req: Request, res: Response): Promise<void> {
  const project = await projectService.getProjectById(Number(req.params.id), req.user);
  res.json({ success: true, data: project });
}

export async function updateProject(req: Request, res: Response): Promise<void> {
  const project = await projectService.updateProject(Number(req.params.id), req.body);
  res.json({ success: true, data: project });
}

export async function createExpenseCategory(req: Request, res: Response): Promise<void> {
  const cat = await projectService.createExpenseCategory(req.body.name, req.user!.companyId);
  res.status(201).json({ success: true, data: cat });
}

export async function listExpenseCategories(req: Request, res: Response): Promise<void> {
  const cats = await projectService.listExpenseCategories(req.user!.companyId);
  res.json({ success: true, data: cats });
}

export async function updateExpenseCategory(req: Request, res: Response): Promise<void> {
  const cat = await projectService.updateExpenseCategory(Number(req.params.id), req.body);
  res.json({ success: true, data: cat });
}
