import { ScanCommand } from '@aws-sdk/lib-dynamodb';
import { docClient } from "./db.js";

export const listTasks = async () => {
  const result = await docClient.send(
    new ScanCommand({ TableName: process.env.TABLE_NAME })
  );

  return result.Task;
};
