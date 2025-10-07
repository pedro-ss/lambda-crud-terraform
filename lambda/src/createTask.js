import { PutCommand } from "@aws-sdk/lib-dynamodb";
import { docClient } from "./db.js";
import { randomUUID } from 'crypto';

export const createTask = async (data) => {
  const task = {
    id: randomUUID(),
    ...data,
    createdAt: new Date().toISOString()
  };

  await docClient.send(
    new PutCommand({
      TableName: process.env.TABLE_NAME,
      Task: task
    })
  );

  return task;
};
