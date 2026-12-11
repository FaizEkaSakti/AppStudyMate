import assert from "node:assert/strict";
import test from "node:test";
import { TaskStatus } from "@app-studymate/shared";
import { taskCreateSchema, taskQuerySchema, taskSchema } from "./tasks.js";

test("task input trims titles and applies defaults", () => {
  const task = taskSchema.parse({
    Title: "  Baca bab 1  ",
    Deadline: "2026-10-20T00:00:00.000Z",
  });

  assert.equal(task.Title, "Baca bab 1");
  assert.equal(task.Description, "");
  assert.equal(task.Status, TaskStatus.TODO);
});

test("task input rejects blank titles, invalid deadlines, and statuses", () => {
  const validTask = {
    Title: "Belajar",
    Deadline: "2026-10-20T00:00:00.000Z",
  };

  assert.equal(taskSchema.safeParse({ ...validTask, Title: "   " }).success, false);
  assert.equal(taskSchema.safeParse({ ...validTask, Deadline: "bukan tanggal" }).success, false);
  assert.equal(taskSchema.safeParse({ ...validTask, Status: "BLOCKED" }).success, false);
});

test("task creation rejects past deadlines but accepts today", () => {
  const now = new Date();
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const yesterday = new Date(today);
  yesterday.setDate(yesterday.getDate() - 1);
  const input = { Title: "Belajar", Description: "" };

  assert.equal(
    taskCreateSchema.safeParse({ ...input, Deadline: yesterday }).success,
    false,
  );
  assert.equal(
    taskCreateSchema.safeParse({ ...input, Deadline: today }).success,
    true,
  );
});

test("task input accepts each supported workflow status and parses its deadline", () => {
  for (const Status of [TaskStatus.TODO, TaskStatus.IN_PROGRESS, TaskStatus.DONE]) {
    const task = taskSchema.parse({
      Title: "Kumpulkan laporan",
      Deadline: "2026-10-20T00:00:00.000Z",
      Status,
    });

    assert.equal(task.Status, Status);
    assert.ok(task.Deadline instanceof Date);
  }
});

test("task query rejects invalid status and reversed date filters", () => {
  assert.equal(taskQuerySchema.safeParse({ Status: "BLOCKED" }).success, false);
  assert.equal(taskQuerySchema.safeParse({ From: "2026-10-20", To: "2026-10-10" }).success, false);
});