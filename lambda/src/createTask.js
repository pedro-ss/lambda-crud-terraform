import { PutCommand } from "@aws-sdk/lib-dynamodb";
import { docClient } from "./db.js";
import { v4 as uuidv4 } from "uuid";

export const createTask = async (data) => {
  const task = {
    id: uuidv4(),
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
