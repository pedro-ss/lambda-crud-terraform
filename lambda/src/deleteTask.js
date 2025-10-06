import { DeleteCommand } from "@aws-sdk/lib-dynamodb";
import { docClient } from "./db.js";

export const deleteTask = async (id) => {
  await docClient.send(
    new DeleteCommand({
      TableName: process.env.TABLE_NAME,
      Key: { id }
    })
  );

  return { message: "Task deleted successfully" };
};
